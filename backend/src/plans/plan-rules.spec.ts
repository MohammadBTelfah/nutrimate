import type { Extraction } from './extraction.schema.js';
import { computeIssues, cycleLength, matchKey, mealsForDay, normalizeExtraction, planDayFor, type MealData } from './plan-rules.js';

const meal = (over: Partial<Extraction['meals'][number]> = {}): Extraction['meals'][number] => ({
  name: 'Breakfast',
  day: null,
  time: '08:00',
  items: [{ name: 'Oats', quantity: 40, unit: 'g', notes: null }],
  instructions: null,
  calories: null,
  proteinG: null,
  carbsG: null,
  fatG: null,
  ...over,
});
const ex = (over: Partial<Extraction> = {}): Extraction => ({
  isNutritionPlan: true,
  title: 'Plan',
  meals: [meal()],
  dailyTotals: null,
  generalNotes: null,
  warnings: [],
  ...over,
});

describe('normalizeExtraction', () => {
  it('keeps valid values and sanitizes text', () => {
    const out = normalizeExtraction(ex({ title: ' <b>My plan</b> ' }));
    expect(out.title).toBe('bMy plan/b');
    expect(out.meals[0]).toMatchObject({ name: 'Breakfast', time: '08:00', items: [{ name: 'Oats', quantity: 40, unit: 'g' }] });
  });

  it('drops invalid times and out-of-range numbers instead of guessing', () => {
    const out = normalizeExtraction(
      ex({ meals: [meal({ time: '8am', calories: -5, proteinG: 99999, items: [{ name: ' ', quantity: 1, unit: null, notes: null }] })] }),
    );
    expect(out.meals[0].time).toBeUndefined();
    expect(out.meals[0].calories).toBeUndefined();
    expect(out.meals[0].proteinG).toBeUndefined();
    expect(out.meals[0].items).toEqual([]);
  });

  it('caps meal count and records a warning', () => {
    const out = normalizeExtraction(ex({ meals: Array.from({ length: 65 }, () => meal()) }));
    expect(out.meals).toHaveLength(60);
    expect(out.aiWarnings).toContain('MEALS_TRUNCATED:60');
  });
});

describe('computeIssues', () => {
  const m = (over: Partial<MealData> = {}): MealData => ({
    name: 'Lunch',
    time: '13:00',
    items: [{ name: 'Rice', quantity: 150, unit: 'g' }],
    ...over,
  });

  it('returns nothing for a consistent plan', () => {
    const meals = [m({ calories: 500, proteinG: 30, carbsG: 60, fatG: 15 })]; // 4*30+4*60+9*15 = 495
    expect(computeIssues(meals, { calories: 500 })).toEqual([]);
  });

  it('flags missing time and quantity', () => {
    const codes = computeIssues([m({ time: undefined, items: [{ name: 'Salad' }] })], undefined).map((i) => i.code);
    expect(codes).toEqual(['MISSING_TIME', 'MISSING_QUANTITY']);
  });

  it('flags macro/calorie and daily total mismatches without changing values', () => {
    const meals = [m({ calories: 300, proteinG: 30, carbsG: 60, fatG: 15 })];
    const issues = computeIssues(meals, { calories: 2000 });
    expect(issues).toContainEqual({ code: 'MACRO_CALORIE_MISMATCH', mealIndex: 0, detail: '495/300' });
    expect(issues).toContainEqual({ code: 'DAILY_TOTAL_MISMATCH', detail: '300/2000' });
    expect(meals[0].calories).toBe(300);
  });

  it('flags allergy matches in Arabic and English', () => {
    const meals = [m({ items: [{ name: 'زبدة الفول السودانيّ', quantity: 1 }, { name: 'Peanut bar', quantity: 1 }] })];
    const issues = computeIssues(meals, undefined, ['فول سوداني', 'peanut']);
    expect(issues.filter((i) => i.code === 'ALLERGY_CONFLICT').map((i) => i.itemIndex)).toEqual([0, 1]);
  });

  it('normalizes Arabic letter variants', () => {
    expect(matchKey('بيضة مسلوقة')).toBe(matchKey('بيضه مسلوقه'));
  });

  it('flags an empty plan', () => {
    expect(computeIssues([], undefined)).toEqual([{ code: 'NO_MEALS' }]);
  });
});

describe('multi-day plans', () => {
  it('counts the plan day from the start date and repeats', () => {
    expect([0, 1, 6, 7, 8].map((n) => planDayFor('2026-12-10', 7, `2026-12-${String(10 + n).padStart(2, '0')}`))).toEqual([1, 2, 7, 1, 2]);
    expect(planDayFor('2026-12-10', 7, '2026-12-09')).toBe(7);
    expect(planDayFor('2026-12-10', 1, '2027-03-01')).toBe(1);
  });

  it("a day's meals include meals without a day", () => {
    const meals: { name: string; day?: number }[] = [{ name: 'a', day: 1 }, { name: 'b', day: 2 }, { name: 'c' }];
    expect(cycleLength(meals)).toBe(2);
    expect(mealsForDay(meals, 2).map((m) => m.name)).toEqual(['b', 'c']);
    expect(cycleLength([{}])).toBe(1);
  });

  it('keeps valid days from extraction and drops invalid ones', () => {
    const out = normalizeExtraction({
      isNutritionPlan: true, title: null, dailyTotals: null, generalNotes: null, warnings: [],
      meals: [meal({ day: 3 }), meal({ day: 9 }), meal({ day: null })],
    });
    expect(out.meals.map((m) => m.day)).toEqual([3, undefined, undefined]);
  });

  it('checks the stated daily total per day', () => {
    const m = (day: number, calories: number): MealData => ({ name: 'M', day, time: '08:00', items: [], calories });
    const issues = computeIssues([m(1, 2000), m(2, 900)], { calories: 2000 });
    expect(issues.filter((i) => i.code === 'DAILY_TOTAL_MISMATCH')).toEqual([{ code: 'DAILY_TOTAL_MISMATCH', detail: '900/2000/2' }]);
  });

  it('flags a missing time once per meal name', () => {
    const m = (name: string, day: number): MealData => ({ name, day, items: [] });
    const issues = computeIssues([m('الفطور', 1), m('الفطور', 2), m('الغداء', 1)], undefined);
    expect(issues.filter((i) => i.code === 'MISSING_TIME')).toEqual([
      { code: 'MISSING_TIME', mealIndex: 0 },
      { code: 'MISSING_TIME', mealIndex: 2 },
    ]);
  });
});
