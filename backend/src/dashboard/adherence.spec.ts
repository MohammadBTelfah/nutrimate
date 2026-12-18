import { Types } from 'mongoose';
import { adherenceDay, streak } from './adherence.js';
import { DashboardService } from './dashboard.service.js';

const lean = <T>(v: T) => ({ lean: () => ({ exec: vi.fn().mockResolvedValue(v) }) });

describe('adherence', () => {
  it('a day is on plan at 80% of its meals', () => {
    expect(adherenceDay('2026-12-01', 5, 4).onPlan).toBe(true);
    expect(adherenceDay('2026-12-01', 5, 3).onPlan).toBe(false);
    expect(adherenceDay('2026-12-01', 0, 0)).toMatchObject({ ratio: null, onPlan: false });
  });

  it('streak counts back from today, or from yesterday while today is open', () => {
    const m = (pairs: [string, boolean][]) => new Map(pairs.map(([d, on]) => [d, adherenceDay(d, 5, on ? 5 : 0)]));
    expect(streak('2026-12-10', m([['2026-12-10', true], ['2026-12-09', true], ['2026-12-08', false]]))).toBe(2);
    expect(streak('2026-12-10', m([['2026-12-10', false], ['2026-12-09', true], ['2026-12-08', true]]))).toBe(2);
    expect(streak('2026-12-10', m([['2026-12-09', false]]))).toBe(0);
  });

  it('service: counts real plan meals and eaten logs per day', async () => {
    const a = { _id: new Types.ObjectId(), name: 'A', items: [{ name: 'x' }] };
    const b = { _id: new Types.ObjectId(), name: 'B', calories: 300, items: [] };
    const water = { _id: new Types.ObjectId(), name: 'Water', items: [] };
    const svc = new DashboardService(
      {} as never,
      { findOne: () => lean({ cycleStart: '2026-12-08', meals: [a, b, water] }) } as never,
      {
        find: () => ({
          select: () =>
            lean([
              { date: '2026-12-09', planMealId: a._id },
              { date: '2026-12-09', planMealId: b._id },
              { date: '2026-12-10', planMealId: a._id },
            ]),
        }),
      } as never,
      {} as never,
      {} as never,
      {} as never,
      { resolve: vi.fn().mockResolvedValue({ _id: new Types.ObjectId() }) } as never,
    );
    const r = await svc.adherence({ id: 'sb' }, '2026-12-10');
    expect(r.days.at(-1)).toMatchObject({ date: '2026-12-10', planned: 2, eaten: 1, onPlan: false });
    expect(r.countedDays).toBe(3);
    expect(r.onPlanDays).toBe(1);
    expect(r.streak).toBe(1);
    expect(r.percent).toBe(50);
  });
});
