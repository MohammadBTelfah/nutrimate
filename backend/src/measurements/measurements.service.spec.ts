import { Types } from 'mongoose';
import { toCanonicalUnit } from './measurement.schema.js';
import { MeasurementsService } from './measurements.service.js';
import { weightProgress } from './progress.js';

const userId = new Types.ObjectId();
const today = new Date().toISOString().slice(0, 10);
const exec = <T>(v: T) => ({ exec: vi.fn().mockResolvedValue(v) });
const chain = <T>(v: T) => ({ sort: () => ({ limit: () => ({ ...exec(v), lean: () => exec(v) }) }) });

function setup(opts: { manual?: unknown[]; reports?: unknown[]; target?: number } = {}) {
  const entries = {
    create: vi.fn(async (d: object) => ({ _id: new Types.ObjectId(), ...d })),
    countDocuments: vi.fn(() => exec(0)),
    find: vi.fn((_q: Record<string, unknown>) => chain(opts.manual ?? [])),
    deleteOne: vi.fn(() => exec({ deletedCount: 1 })),
  };
  const reports = { find: vi.fn((_q: Record<string, unknown>) => chain(opts.reports ?? [])) };
  const profiles = { findOne: () => ({ lean: () => exec(opts.target ? { targetWeightKg: opts.target } : null) }) };
  const service = new MeasurementsService(entries as never, reports as never, profiles as never, {
    resolve: vi.fn().mockResolvedValue({ _id: userId }),
  } as never);
  return { service, entries, reports };
}

describe('units and progress', () => {
  it('converts to canonical units and rejects mismatches', () => {
    expect(toCanonicalUnit('weight', 180, 'lb')).toBe(81.65);
    expect(toCanonicalUnit('waist', 34, 'in')).toBe(86.36);
    expect(toCanonicalUnit('weight', 80, 'cm')).toBeNull();
  });

  it('progress toward the target weight', () => {
    const pts = [
      { date: '2026-09-01', value: 90 },
      { date: '2026-12-01', value: 84 },
    ];
    expect(weightProgress(pts, 78)).toEqual({ start: 90, current: 84, target: 78, toGoKg: 6, percent: 50 });
    expect(weightProgress([{ date: 'x', value: 80 }, { date: 'y', value: 82 }], 78)!.percent).toBe(-100);
    expect(weightProgress(pts, null)).toBeNull();
    expect(weightProgress([], 78)).toBeNull();
  });
});

describe('MeasurementsService', () => {
  it('stores canonical value and unit', async () => {
    const { service, entries } = setup();
    const res = await service.create({ id: 'sb' }, { type: 'weight', value: 180, unit: 'lb', date: today, source: 'home' });
    expect(res).toMatchObject({ value: 81.65, unit: 'kg', source: 'home' });
    expect(entries.create.mock.calls[0][0]).toMatchObject({ user: userId });
  });

  it.each([
    [{ type: 'weight', value: 80, unit: 'cm' }, 'UNIT_MISMATCH'],
    [{ type: 'weight', value: 900, unit: 'kg' }, 'OUT_OF_RANGE'],
    [{ type: 'bodyFatPercent', value: 95, unit: '%' }, 'OUT_OF_RANGE'],
  ] as const)('rejects %j', async (patch, code) => {
    const { service } = setup();
    await expect(service.create({ id: 'sb' }, { ...patch, date: today, source: 'home' })).rejects.toMatchObject({
      status: 400,
      response: expect.objectContaining({ code }),
    });
  });

  it('weight series merges entries and confirmed reports, with sources and progress', async () => {
    const { service, entries, reports } = setup({
      manual: [{ _id: new Types.ObjectId(), date: '2026-12-01', value: 84, source: 'home' }],
      reports: [{ _id: new Types.ObjectId(), visitDate: new Date('2026-09-01'), measurements: [{ key: 'weight', value: 90 }] }],
      target: 78,
    });
    const s = await service.series({ id: 'sb' }, 'weight', '2026-01-01');
    expect(s.points.map((p) => [p.date, p.value, p.source])).toEqual([
      ['2026-09-01', 90, 'body-report'],
      ['2026-12-01', 84, 'home'],
    ]);
    expect(s.progress).toMatchObject({ percent: 50, toGoKg: 6 });
    expect(entries.find.mock.calls[0][0]).toMatchObject({ user: userId, type: 'weight', date: { $gte: '2026-01-01' } });
    expect(reports.find.mock.calls[0][0]).toMatchObject({ user: userId, status: 'confirmed' });
  });

  it('report-only metrics skip manual entries; chest skips reports', async () => {
    const a = setup();
    await a.service.series({ id: 'sb' }, 'skeletalMuscleMass', undefined);
    expect(a.entries.find).not.toHaveBeenCalled();
    const b = setup();
    await b.service.series({ id: 'sb' }, 'chest', undefined);
    expect(b.reports.find).not.toHaveBeenCalled();
  });

  it('rejects unknown metrics', async () => {
    await expect(setup().service.series({ id: 'sb' }, 'height', undefined)).rejects.toMatchObject({ status: 400 });
    for (const key of ['toString', '__proto__', 'constructor', 'hasOwnProperty']) {
      await expect(setup().service.series({ id: 'sb' }, key, undefined)).rejects.toMatchObject({ status: 400 });
    }
  });
});
