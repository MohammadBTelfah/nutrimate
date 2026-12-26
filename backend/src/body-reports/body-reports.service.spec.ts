import { Types } from 'mongoose';
import { ExtractionError } from '../ai/document-ai.service.js';
import { BodyReportsService } from './body-reports.service.js';

const auth = { id: 'sb-1' };
const userId = new Types.ObjectId();
const PDF = Buffer.from('%PDF-1.7 report');
const flush = () => new Promise((r) => setTimeout(r, 0));
const exec = <T>(v: T) => ({ exec: vi.fn().mockResolvedValue(v) });

function setup(opts: { ai?: boolean; existing?: Record<string, unknown>; newer?: boolean } = {}) {
  const docs: Record<string, unknown>[] = [];
  const mkDoc = (d: Record<string, unknown>) => {
    const doc: Record<string, unknown> = {
      _id: new Types.ObjectId(),
      measurements: [],
      extracted: [],
      corrections: [],
      aiWarnings: [],
      attempts: 0,
      createdAt: new Date(),
      ...d,
    };
    doc.set = (patch: Record<string, unknown>) => Object.assign(doc, patch);
    doc.save = vi.fn();
    return doc;
  };
  const reports = {
    create: vi.fn(async (d: Record<string, unknown>) => {
      const doc = mkDoc(d);
      docs.push(doc);
      return doc;
    }),
    findOne: vi.fn(() => exec(opts.existing ? mkDoc(opts.existing) : null)),
    countDocuments: vi.fn(() => exec(0)),
    updateOne: vi.fn(() => ({ catch: vi.fn() })),
    exists: vi.fn(() => exec(opts.newer ? { _id: 'x' } : null)),
  };
  const profiles = { updateOne: vi.fn(() => exec({ matchedCount: 1 })) };
  const users = { resolve: vi.fn().mockResolvedValue({ _id: userId }) };
  const storage = { configured: true, upload: vi.fn() };
  const ai = {
    configured: opts.ai ?? true,
    extract: vi.fn().mockResolvedValue({
      isBodyCompositionReport: true,
      visitDate: '2026-11-20',
      device: 'InBody 570',
      measurements: [{ key: 'weight', label: 'Weight', value: 190, unit: 'lb' }],
      warnings: [],
    }),
  };
  const service = new BodyReportsService(reports as never, users as never, storage as never, ai as never, { get: () => 10 } as never, profiles as never);
  return { service, reports, storage, ai, docs, profiles };
}

describe('BodyReportsService', () => {
  it('upload stores under body-reports/ and saves the converted AI reading as a draft', async () => {
    const { service, reports, storage } = setup();
    const res = await service.upload(auth, { buffer: PDF, size: PDF.length });
    expect(res.status).toBe('extracting');
    expect(storage.upload.mock.calls[0][0]).toMatch(new RegExp(`^body-reports/${userId.toString()}/[a-f0-9]{24}\\.pdf$`));
    await flush();
    const update = (reports.updateOne.mock.calls[0] as unknown[])[1] as { $set: Record<string, unknown> };
    expect(update.$set.status).toBe('review');
    expect(update.$set.measurements).toEqual([{ key: 'weight', value: 86.18, unit: 'kg' }]);
    expect(update.$set.extracted).toEqual(update.$set.measurements);
  });

  it('marks non-reports as failed with a code', async () => {
    const { service, reports, ai } = setup();
    ai.extract.mockResolvedValue({ isBodyCompositionReport: false, visitDate: null, device: null, measurements: [], warnings: [] });
    await service.upload(auth, { buffer: PDF, size: PDF.length });
    await flush();
    expect((reports.updateOne.mock.calls[0] as unknown[])[1]).toEqual({ $set: { status: 'failed', failureCode: 'NOT_A_REPORT' } });
  });

  it('upload needs AI configured; manual entry does not', async () => {
    const { service, reports } = setup({ ai: false });
    await expect(service.upload(auth, { buffer: PDF, size: PDF.length })).rejects.toMatchObject({ status: 503 });
    const res = await service.createManual(auth, {
      visitDate: '2026-12-01',
      measurements: [{ key: 'weight', value: 84, unit: 'lb' }, { key: 'other', label: 'Phase angle', value: 5.5, unit: '°' }],
    });
    expect(res.status).toBe('confirmed');
    expect(res.measurements).toEqual([
      { key: 'weight', label: null, value: 84, unit: 'kg', low: null, high: null },
      { key: 'other', label: 'Phase angle', value: 5.5, unit: '°', low: null, high: null },
    ]);
    expect(reports.create.mock.calls[0][0].source).toBeUndefined();
  });

  it('the newest visit updates the profile weight; an older one does not', async () => {
    const { service, profiles } = setup();
    const res = await service.createManual(auth, { visitDate: '2026-12-01', measurements: [{ key: 'weight', value: 82.46 }] });
    expect(res.profileWeightKg).toBe(82.5);
    expect(profiles.updateOne).toHaveBeenCalledWith({ user: userId }, { $set: { weightKg: 82.5 } });

    const old = setup({ newer: true });
    const r2 = await old.service.createManual(auth, { visitDate: '2026-10-01', measurements: [{ key: 'weight', value: 85 }] });
    expect(r2.profileWeightKg).toBeNull();
    expect(old.profiles.updateOne).not.toHaveBeenCalled();
  });

  it('confirm records the user corrections against the AI reading', async () => {
    const { service } = setup({
      existing: { status: 'review', extracted: [{ key: 'weight', value: 86.18, unit: 'kg' }] },
    });
    const res = await service.confirm(auth, 'a'.repeat(24), {
      visitDate: '2026-11-20',
      measurements: [{ key: 'weight', value: 86.2 }],
    });
    expect(res.status).toBe('confirmed');
    expect(res.corrections).toEqual([{ key: 'weight', label: null, from: 86.18, to: 86.2 }]);
  });

  it.each([
    ['future date', { visitDate: '2099-01-01', measurements: [{ key: 'weight', value: 80 }] }, 'INVALID_VISIT_DATE'],
    ['impossible date', { visitDate: '2026-02-30', measurements: [{ key: 'weight', value: 80 }] }, 'INVALID_VISIT_DATE'],
    ['out of range', { visitDate: '2026-12-01', measurements: [{ key: 'weight', value: 900 }] }, 'INVALID_MEASUREMENT'],
  ])('manual rejects %s', async (_, dto, code) => {
    const { service } = setup();
    await expect(service.createManual(auth, dto)).rejects.toMatchObject({ status: 400, response: expect.objectContaining({ code }) });
  });

  it('extraction errors are stored as codes', async () => {
    const { service, reports, ai } = setup();
    ai.extract.mockRejectedValue(new ExtractionError('AI_BUSY'));
    await service.upload(auth, { buffer: PDF, size: PDF.length });
    await flush();
    expect((reports.updateOne.mock.calls[0] as unknown[])[1]).toEqual({ $set: { status: 'failed', failureCode: 'AI_BUSY' } });
  });

  it('the daily AI budget does not use up an attempt', async () => {
    const { service, reports, ai } = setup();
    ai.extract.mockRejectedValue(new ExtractionError('AI_BUDGET_REACHED'));
    await service.upload(auth, { buffer: PDF, size: PDF.length });
    await flush();
    expect((reports.updateOne.mock.calls[0] as unknown[])[1]).toEqual({
      $set: { status: 'failed', failureCode: 'AI_BUDGET_REACHED' },
      $inc: { attempts: -1 },
    });
  });
});
