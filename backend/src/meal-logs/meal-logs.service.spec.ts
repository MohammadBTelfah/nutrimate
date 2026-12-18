import { Types } from 'mongoose';
import { MealLogsService, consumedTotals } from './meal-logs.service.js';

const userId = new Types.ObjectId();
const mealId = new Types.ObjectId();
const today = new Date().toISOString().slice(0, 10);
const exec = <T>(v: T) => ({ exec: vi.fn().mockResolvedValue(v) });

function setup(plan: unknown = { _id: new Types.ObjectId(), meals: [{ _id: mealId, name: 'Lunch', calories: 600, proteinG: 40, carbsG: null, fatG: 20 }] }) {
  const logs = {
    findOneAndUpdate: vi.fn((_f: unknown, u: { $set: object }) => ({ orFail: () => exec({ _id: new Types.ObjectId(), date: today, planMealId: mealId, ...u.$set }) })),
    create: vi.fn(async (d: object) => ({ _id: new Types.ObjectId(), ...d })),
    countDocuments: vi.fn(() => exec(0)),
  };
  const plans = { findOne: vi.fn((_q: Record<string, unknown>) => exec(plan)) };
  const rice = { name: 'Rice', calories: 195, proteinG: 4.1, carbsG: 42.3, fatG: 0.5, basis: 'database' };
  const foods = { resolveItems: vi.fn(async (_u: unknown, items: unknown[]) => items.map(() => rice)) };
  const users = { resolve: vi.fn().mockResolvedValue({ _id: userId }) };
  return { service: new MealLogsService(logs as never, plans as never, foods as never, users as never), logs, plans, foods };
}

describe('MealLogsService', () => {
  it('"ate as planned" copies the plan values with basis "plan" (unknowns stay unknown)', async () => {
    const { service, plans } = setup();
    const res = await service.save({ id: 'sb' }, { date: today, status: 'eaten', planMealId: mealId.toString(), asPlanned: true, name: 'Lunch' });
    expect(plans.findOne.mock.calls[0][0]).toMatchObject({ user: userId, isActive: true });
    expect(res.items).toEqual([expect.objectContaining({ basis: 'plan', calories: 600, carbsG: null })]);
    expect(res.totals).toMatchObject({ calories: 600, incompleteItems: 1 });
  });

  it('keeps the picked alternatives (cleaned) only with "ate as planned"', async () => {
    const { service } = setup();
    const res = await service.save({ id: 'sb' }, { date: today, status: 'eaten', planMealId: mealId.toString(), asPlanned: true, name: 'Lunch', choices: [' Coffee ', 'Tea<>', ''] });
    expect(res.choices).toEqual(['Coffee', 'Tea']);
    expect(res.totals).toMatchObject({ calories: 600 });
    const skipped = await service.save({ id: 'sb' }, { date: today, status: 'skipped', planMealId: mealId.toString(), name: 'Lunch', choices: ['Coffee'] });
    expect(skipped.choices).toEqual([]);
  });

  it('skipped stores no food even if items are sent', async () => {
    const { service, foods } = setup();
    const res = await service.save({ id: 'sb' }, { date: today, status: 'skipped', planMealId: mealId.toString(), name: 'Lunch', items: [{ name: 'x', calories: 1 }] });
    expect(res.items).toEqual([]);
    expect(foods.resolveItems).not.toHaveBeenCalled();
  });

  it('a meal not in the active plan is rejected', async () => {
    const { service } = setup(null);
    await expect(service.save({ id: 'sb' }, { date: today, status: 'eaten', planMealId: mealId.toString(), asPlanned: true, name: 'x' })).rejects.toMatchObject({ status: 404 });
  });

  it('extra meals use the food database and need items when eaten', async () => {
    const { service, logs } = setup();
    const res = await service.save({ id: 'sb' }, { date: today, status: 'eaten', name: 'Snack', items: [{ name: 'Rice', foodId: 'x', amount: 150 }] });
    expect(logs.create).toHaveBeenCalled();
    expect(res.totals.calories).toBe(195);
    await expect(service.save({ id: 'sb' }, { date: today, status: 'eaten', name: 'Snack', items: [] })).rejects.toMatchObject({ status: 400 });
    await expect(service.save({ id: 'sb' }, { date: today, status: 'eaten', name: 'Snack', asPlanned: true })).rejects.toMatchObject({ status: 400 });
  });

  it('rejects future or malformed dates', async () => {
    const { service } = setup();
    await expect(service.save({ id: 'sb' }, { date: '2099-01-01', status: 'skipped', name: 'x' })).rejects.toMatchObject({ status: 400 });
    await expect(service.day({ id: 'sb' }, '2026-02-30')).rejects.toMatchObject({ status: 400 });
  });

  it('consumed totals count only eaten meals', () => {
    const item = { name: 'x', calories: 100, proteinG: 1, carbsG: 1, fatG: 1, basis: 'user' as const };
    expect(
      consumedTotals([
        { status: 'eaten', items: [item] },
        { status: 'skipped', items: [item] },
        { status: 'later', items: [item] },
      ]).calories,
    ).toBe(100);
  });
});
