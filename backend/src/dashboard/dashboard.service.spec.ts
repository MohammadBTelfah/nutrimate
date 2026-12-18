import { Types } from 'mongoose';
import { DashboardService } from './dashboard.service.js';

const userId = new Types.ObjectId();
const today = new Date().toISOString().slice(0, 10);
const lean = <T>(v: T) => ({ lean: () => ({ exec: vi.fn().mockResolvedValue(v) }) });
const m = (name: string, time: string, calories: number) => ({ _id: new Types.ObjectId(), name, time, calories, proteinG: 10, carbsG: 10, fatG: 5 });
const breakfast = m('Breakfast', '08:00', 400);
const lunch = m('Lunch', '14:00', 600);
const dinner = { ...m('Dinner', '20:00', 500), scheduledTime: '19:30' };

function setup(opts: { profile?: boolean; logs?: unknown[]; body?: unknown; entry?: unknown; plan?: unknown } = {}) {
  const profile = {
    dateOfBirth: new Date('1996-01-01'),
    gender: 'male',
    heightCm: 178,
    weightKg: 85,
    targetWeightKg: 78,
    activityLevel: 'moderate',
    goal: 'lose',
  };
  const service = new DashboardService(
    { findOne: () => lean(opts.profile === false ? null : profile) } as never,
    { findOne: () => lean(opts.plan ?? { meals: [dinner, lunch, breakfast], dailyTotals: { calories: 1500 } }) } as never,
    { find: () => lean(opts.logs ?? []) } as never,
    { findOne: () => ({ sort: () => lean(opts.body ?? null) }) } as never,
    { findOne: () => ({ sort: () => lean(opts.entry ?? null) }) } as never,
    { dayFor: vi.fn().mockResolvedValue({ totalMl: 750, goalMl: null }) } as never,
    { resolve: vi.fn().mockResolvedValue({ _id: userId }) } as never,
  );
  return service;
}

describe('DashboardService', () => {
  it("weekly plan: only today's day of the plan counts", async () => {
    const day = (d: number, name: string, calories: number) => ({ ...m(name, '08:00', calories), day: d });
    const yesterday = new Date(Date.parse(`${today}T00:00:00Z`) - 86_400_000).toISOString().slice(0, 10);
    const d = await setup({
      plan: { cycleStart: yesterday, meals: [day(1, 'D1 breakfast', 300), day(2, 'D2 breakfast', 500), { ...m('Water', '07:00', 0) }] },
    }).get({ id: 'sb' }, today, '06:00');
    expect(d.meals.planned).toBe(2);
    expect(d.planned).toMatchObject({ calories: 500 });
    expect(d.upcomingMeal?.name).toBe('Water');
  });

  it('keeps planned, consumed and target separate; planned meals are not counted as eaten', async () => {
    const d = await setup({
      logs: [
        { status: 'eaten', planMealId: breakfast._id, items: [{ calories: 420, proteinG: 20, carbsG: 50, fatG: 10, basis: 'user' }] },
        { status: 'skipped', planMealId: lunch._id, items: [] },
      ],
    }).get({ id: 'sb' }, today, '12:00');
    expect(d.planned).toMatchObject({ calories: 1500, dailyTotalWritten: 1500 });
    expect(d.consumed.calories).toBe(420);
    expect(d.remainingCalories).toBe(d.targets!.calories - 420);
    expect(d.meals).toMatchObject({ planned: 3, eaten: 1, eatenPlanned: 1, skipped: 1, later: 0 });
    // lunch was skipped, so the next unrecorded meal after 12:00 is dinner at its custom time
    expect(d.upcomingMeal).toEqual({ id: dinner._id.toString(), name: 'Dinner', time: '19:30' });
    expect(d.water).toEqual({ totalMl: 750, goalMl: null });
  });

  it('current weight prefers the latest body report, else the profile', async () => {
    const withBody = await setup({
      body: { _id: new Types.ObjectId(), visitDate: new Date('2026-11-20'), measurements: [{ key: 'weight', value: 83.2 }] },
    }).get({ id: 'sb' }, today, undefined);
    expect(withBody.weight).toEqual({ currentKg: 83.2, source: 'body-report', targetKg: 78, date: '2026-11-20' });
    expect(withBody.latestBody).toMatchObject({ visitDate: '2026-11-20', bodyFatPercent: null });
    const noBody = await setup().get({ id: 'sb' }, today, undefined);
    expect(noBody.weight.source).toBe('profile');
  });

  it('a newer manual weight entry beats an older report', async () => {
    const body = { _id: new Types.ObjectId(), visitDate: new Date('2026-11-20'), measurements: [{ key: 'weight', value: 83.2 }] };
    const newer = await setup({ body, entry: { value: 82.5, date: '2026-12-10' } }).get({ id: 'sb' }, today, undefined);
    expect(newer.weight).toMatchObject({ currentKg: 82.5, source: 'measurement', date: '2026-12-10' });
    const older = await setup({ body, entry: { value: 90, date: '2026-10-01' } }).get({ id: 'sb' }, today, undefined);
    expect(older.weight.source).toBe('body-report');
  });

  it('no profile: no targets and no remaining (nothing invented)', async () => {
    const d = await setup({ profile: false, plan: { meals: [] } }).get({ id: 'sb' }, today, undefined);
    expect(d.targets).toBeNull();
    expect(d.remainingCalories).toBeNull();
  });

  it("the active plan's day sets the target: written total first, else its meals (estimates flagged)", async () => {
    const written = await setup().get({ id: 'sb' }, today, undefined);
    expect(written.targets).toMatchObject({ calories: 1500, source: 'plan', isEstimate: false });
    expect(written.remainingCalories).toBe(1500);

    const est = { _id: new Types.ObjectId(), name: 'Breakfast', time: '08:00', estimate: { calories: 390, proteinG: 25, carbsG: 42, fatG: 13 } };
    const fromMeals = await setup({ plan: { meals: [est, lunch] } }).get({ id: 'sb' }, today, undefined);
    expect(fromMeals.targets).toMatchObject({ calories: 990, proteinG: 35, source: 'plan', isEstimate: true });
    expect(fromMeals.planned).toMatchObject({ calories: 990, estimated: true });

    const noCalories = await setup({ plan: { meals: [{ _id: new Types.ObjectId(), name: 'Snack', time: '10:00' }] } }).get({ id: 'sb' }, today, undefined);
    expect(noCalories.targets).toMatchObject({ source: 'profile', isEstimate: true });
  });

  it('rejects a bad time', async () => {
    await expect(setup().get({ id: 'sb' }, today, '25:00')).rejects.toMatchObject({ status: 400 });
  });
});
