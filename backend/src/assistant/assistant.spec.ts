import { HttpException } from '@nestjs/common';
import { Types } from 'mongoose';
import { AiQuotaService, AI_DAILY_LIMITS } from './ai-usage.js';
import { computeWeeklyStats, weekDays } from './insights.js';
import { normalizeMealPhoto } from './meal-photo.js';
import { normalizePlanEstimate } from './plan-estimate.js';
import { mealNutrients } from '../plans/plan-rules.js';
import * as explain from './report-explain.js';

describe('normalizeMealPhoto', () => {
  it('drops impossible numbers, empty names and caps lists', () => {
    const r = normalizeMealPhoto({
      isFood: true,
      items: [
        { name: ' Rice<> ', estimatedGrams: 150.04, calories: -5, proteinG: 4, carbsG: 99999, fatG: null, confidence: 'medium' },
        { name: '   ', estimatedGrams: 10, calories: 10, proteinG: 1, carbsG: 1, fatG: 1, confidence: 'low' },
      ],
      warnings: ['Oil not visible', ''],
    });
    expect(r.items).toEqual([{ name: 'Rice', estimatedGrams: 150, calories: null, proteinG: 4, carbsG: null, fatG: null, confidence: 'medium' }]);
    expect(r.warnings).toEqual(['Oil not visible']);
  });
});

describe('computeWeeklyStats', () => {
  const m1 = new Types.ObjectId();
  const m2 = new Types.ObjectId();
  const plan = { meals: [{ _id: m1, day: null }, { _id: m2, day: null }], cycleStart: '2026-12-01' };

  it('counts planned/eaten/skipped from records only and averages recorded calories', () => {
    const days = weekDays('2026-12-07').map((date) => ({ date, logs: [] as never[], waterMl: 0 }));
    expect(days[0].date).toBe('2026-12-01');
    days[0].logs = [
      { status: 'eaten', planMealId: m1, items: [{ calories: 400 }] },
      { status: 'skipped', planMealId: m2, items: [] },
    ] as never;
    days[1].logs = [{ status: 'eaten', items: [{ calories: 600 }, { calories: null }] }] as never;
    days[1].waterMl = 2500;
    const s = computeWeeklyStats({
      to: '2026-12-07',
      days,
      plan,
      planStart: '2026-12-03',
      calorieTarget: 2000,
      waterGoalMl: 2000,
      weights: [{ date: '2026-12-07', kg: 79 }, { date: '2026-12-02', kg: 80 }],
    });
    // Plan starts on the 3rd: 5 days × 2 meals; day-1 records predate it.
    expect(s.plannedMeals).toBe(10);
    expect(s.eatenPlanned).toBe(0);
    expect(s.extraMeals).toBe(1);
    expect(s.avgCaloriesRecorded).toBe(500);
    expect(s.itemsWithoutCalories).toBe(1);
    expect(s.waterGoalDays).toBe(1);
    expect(s.daysWithRecords).toBe(2);
    expect([s.weightStart, s.weightEnd]).toEqual([80, 79]);
  });

  it('a single weight gives no end value', () => {
    const s = computeWeeklyStats({ to: '2026-12-07', days: [], plan: null, planStart: null, calorieTarget: null, waterGoalMl: null, weights: [{ date: '2026-12-05', kg: 80 }] });
    expect([s.weightStart, s.weightEnd, s.avgCaloriesRecorded]).toEqual([80, null, null]);
  });
});

describe('AiQuotaService', () => {
  it('maps a unique-index clash at the limit to 429 AI_DAILY_LIMIT', async () => {
    const usage = { updateOne: vi.fn().mockReturnValue({ exec: () => Promise.reject(Object.assign(new Error('dup'), { code: 11000 })) }) };
    const q = new AiQuotaService(usage as never);
    const err = await q.take(new Types.ObjectId(), 'chat').catch((e: unknown) => e);
    expect(err).toBeInstanceOf(HttpException);
    expect((err as HttpException).getStatus()).toBe(429);
    expect((err as HttpException).getResponse()).toEqual({ code: 'AI_DAILY_LIMIT', limit: AI_DAILY_LIMITS.chat });
  });

  it('counts only under the limit and can give a call back', async () => {
    const updateOne = vi.fn().mockReturnValue({ exec: () => Promise.resolve({}) });
    const q = new AiQuotaService({ updateOne } as never);
    const user = new Types.ObjectId();
    const t = await q.take(user, 'mealPhoto', new Date('2026-12-17T10:00:00Z'));
    expect(updateOne.mock.calls[0][0]).toEqual({ user, kind: 'mealPhoto', day: '2026-12-17', count: { $lt: AI_DAILY_LIMITS.mealPhoto } });
    await t.release();
    expect(updateOne.mock.calls[1][1]).toEqual({ $inc: { count: -1 } });
  });
});

describe('reportComparison', () => {
  it('pairs each value with the previous visit and keeps printed ranges', () => {
    const { reportComparison } = explain;
    const r = reportComparison(
      { visitDate: '2026-12-17', measurements: [
        { key: 'weight', value: 80, unit: 'kg', low: 60, high: 75 },
        { key: 'bodyFatMass', value: 20.5, unit: 'kg' },
        { key: 'other', label: 'Phase angle', value: 5, unit: '°' },
      ] },
      { visitDate: '2026-12-10', measurements: [
        { key: 'weight', value: 81.2, unit: 'kg' },
        { key: 'bodyFatMass', value: 21.7, unit: 'kg' },
      ] },
    );
    expect(r.daysBetween).toBe(7);
    expect(r.metrics).toEqual([
      { metric: 'weight', unit: 'kg', value: 80, printedNormalRange: [60, 75], previous: 81.2, change: -1.2 },
      { metric: 'bodyFatMass', unit: 'kg', value: 20.5, printedNormalRange: null, previous: 21.7, change: -1.2 },
      { metric: 'Phase angle', unit: '°', value: 5, printedNormalRange: null, previous: null, change: null },
    ]);
    expect(reportComparison({ visitDate: '2026-12-17', measurements: [] }, null).previousVisitDate).toBeNull();
  });
});

describe('plan meal estimates', () => {
  it('keeps only requested meals with sane values', () => {
    const out = normalizePlanEstimate(
      {
        meals: [
          { i: 0, calories: 412.6, proteinG: 20.04, carbsG: 50, fatG: 12 },
          { i: 0, calories: 999, proteinG: 1, carbsG: 1, fatG: 1 },
          { i: 1, calories: -3, proteinG: 1, carbsG: 1, fatG: 1 },
          { i: 7, calories: 100, proteinG: 1, carbsG: 1, fatG: 1 },
        ],
      },
      new Set([0, 1]),
    );
    expect([...out]).toEqual([[0, { calories: 413, proteinG: 20, carbsG: 50, fatG: 12 }]]);
  });

  it('prefers the dietitian\'s written values over the estimate', () => {
    expect(mealNutrients({ calories: 300, proteinG: 10, estimate: { calories: 500 } })).toMatchObject({ calories: 300, estimated: false });
    expect(mealNutrients({ estimate: { calories: 500, proteinG: 20, carbsG: 40, fatG: 10 } })).toEqual({
      calories: 500, proteinG: 20, carbsG: 40, fatG: 10, estimated: true,
    });
    expect(mealNutrients({})).toMatchObject({ calories: null, estimated: false });
  });
});

describe('normalizeFoodSwap', () => {
  it('keeps up to 3 sane options with clean text and drops bad ones', async () => {
    const { normalizeFoodSwap } = await import('./food-swap.js');
    const o = (name: string, calories: number) => ({ name, amount: 100.04, unit: 'g', calories, proteinG: 20, carbsG: 1, fatG: 5, note: 'ok' });
    const r = normalizeFoodSwap({
      original: { calories: 130.4, proteinG: 25 },
      options: [o('Chicken <b>', 130), o('Bad', -5), o('', 100), o('Eggs', 140), o('Labneh', 120), o('Fourth', 125)],
    });
    expect(r.original).toEqual({ calories: 130, proteinG: 25 });
    expect(r.options.map((x) => x.name)).toEqual(['Chicken b', 'Eggs', 'Labneh']);
    expect(r.options[0]).toMatchObject({ amount: 100, unit: 'g' });
  });
});

describe('plan generation', () => {
  it('targets the dietitian level, never below the floor', async () => {
    const { generationTarget } = await import('./plan-generate.js');
    expect(generationTarget(1802, 2850, 'male')).toBe(1800);
    expect(generationTarget(null, 2850, 'male')).toBe(2850);
    expect(generationTarget(900, 2000, 'female')).toBe(1200);
    expect(generationTarget(null, null, 'male')).toBe(1500);
  });

  it('stores every number as an estimate and flags days far off target', async () => {
    const { finalizeGenerated } = await import('./plan-generate.js');
    const meal = (day: number, calories: number) => ({
      name: 'فطور', day, time: '08:00', instructions: null, calories, proteinG: 30, carbsG: 40, fatG: 10,
      items: [{ name: 'لبنة', quantity: 2, unit: 'ملعقة', notes: null }],
    });
    const r = finalizeGenerated(
      { isNutritionPlan: true, title: 'جدول', meals: [meal(1, 1800), meal(2, 1200)], dailyTotals: { calories: 9999, proteinG: null, carbsG: null, fatG: null }, generalNotes: 'اشرب مي', warnings: [] },
      1800,
    );
    expect(r.meals[0]).toMatchObject({ day: 1, estimate: { calories: 1800, proteinG: 30 } });
    expect(r.meals[0]).not.toHaveProperty('calories');
    expect(r.aiWarnings).toEqual(['DAY_OFF_TARGET:2:1200']);
    expect(r.days).toBe(2);
  });

  it('average daily calories of a template counts shared meals on every day', async () => {
    const { sumNutrientsForDays } = await import('../plans/plan-rules.js');
    expect(sumNutrientsForDays([{ calories: 200 }, { day: 1, calories: 1000 }, { day: 2, calories: 1400 }])).toBe(1400);
    expect(sumNutrientsForDays([{ calories: null }])).toBeNull();
  });
});

describe('plan generation guard', () => {
  async function build(recent: boolean) {
    const { AssistantService } = await import('./assistant.service.js');
    let release!: () => void;
    const run = vi.fn(() => new Promise((r) => (release = () => r({ id: 'p' }))));
    const plans = { exists: vi.fn(() => ({ exec: async () => (recent ? { _id: 'x' } : null) })) };
    const users = { resolve: async () => ({ _id: { toString: () => 'u1' } }) };
    const svc = new AssistantService(null as never, plans as never, null as never, null as never, null as never, users as never, null as never, null as never, null as never);
    (svc as unknown as { runGeneratePlan: typeof run }).runGeneratePlan = run;
    return { svc, run, done: () => release() };
  }

  it('refuses a second request while one is running, then allows the next', async () => {
    const { svc, run, done } = await build(false);
    const first = svc.generatePlan({ id: 'a' } as never, { lang: 'ar' });
    await new Promise((r) => setTimeout(r, 0));
    await expect(svc.generatePlan({ id: 'a' } as never, { lang: 'ar' })).rejects.toMatchObject({ response: { code: 'GENERATION_IN_PROGRESS' } });
    done();
    await first;
    expect(run).toHaveBeenCalledTimes(1);
  });

  it('refuses a repeat within the cooldown without calling the AI', async () => {
    const { svc, run } = await build(true);
    await expect(svc.generatePlan({ id: 'a' } as never, { lang: 'ar' })).rejects.toMatchObject({ response: { code: 'GENERATION_IN_PROGRESS' } });
    expect(run).not.toHaveBeenCalled();
  });
});

describe('plan variety', () => {
  it('picks a focus from the list and collects distinct recent dishes', async () => {
    const { pickVarietyFocus, recentDishes, VARIETY_FOCUSES } = await import('./plan-generate.js');
    expect(pickVarietyFocus(() => 0)).toBe(VARIETY_FOCUSES[0]);
    expect(pickVarietyFocus(() => 0.999)).toBe(VARIETY_FOCUSES[VARIETY_FOCUSES.length - 1]);
    const plans = [
      { meals: [{ items: [{ name: 'فريكة بالدجاج' }, { name: ' لبنة ' }] }] },
      { meals: [{ items: [{ name: 'لبنة' }, { name: 'سمك مشوي' }, {}] }] },
    ];
    expect(recentDishes(plans)).toEqual(['فريكة بالدجاج', 'لبنة', 'سمك مشوي']);
    expect(recentDishes([])).toEqual([]);
  });
});
