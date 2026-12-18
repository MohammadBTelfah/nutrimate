import { Types } from 'mongoose';
import { ExtractionError } from './plan-extractor.service.js';
import { PlansService } from './plans.service.js';

const PDF = Buffer.from('%PDF-1.7 fake plan');
const auth = { id: 'sb-1' };
const userId = new Types.ObjectId();
const flush = () => new Promise((r) => setTimeout(r, 0));
const exec = <T>(v: T) => ({ exec: vi.fn().mockResolvedValue(v) });

function setup(opts: { storage?: boolean; ai?: boolean; count?: number; pending?: number } = {}) {
  const plans = {
    create: vi.fn(async (d: Record<string, unknown>) => ({
      _id: new Types.ObjectId(),
      ...d,
      isActive: false,
      meals: [],
      aiWarnings: [],
      issues: [],
      createdAt: new Date(),
    })),
    countDocuments: vi.fn((q: { status?: string }) => exec(q.status ? (opts.pending ?? 0) : (opts.count ?? 0))),
    updateOne: vi.fn(() => ({ catch: vi.fn() })),
    updateMany: vi.fn(),
  };
  const profiles = { findOne: vi.fn(() => ({ select: () => ({ lean: () => exec({ allergies: ['peanut'] }) }) })) };
  const users = { resolve: vi.fn().mockResolvedValue({ _id: userId }) };
  const storage = { configured: opts.storage ?? true, upload: vi.fn() };
  const extractor = {
    configured: opts.ai ?? true,
    extract: vi.fn().mockResolvedValue({
      isNutritionPlan: true,
      title: 'Plan',
      meals: [
        {
          name: 'Snack',
          time: null,
          items: [{ name: 'Peanut butter', quantity: 15, unit: 'g', notes: null }],
          instructions: null,
          calories: null,
          proteinG: null,
          carbsG: null,
          fatG: null,
        },
      ],
      dailyTotals: null,
      generalNotes: null,
      warnings: [],
    }),
  };
  const config = { get: () => 10 };
  const service = new PlansService(
    plans as never,
    profiles as never,
    users as never,
    storage as never,
    extractor as never,
    config as never,
  );
  return { service, plans, storage, extractor };
}

describe('PlansService.upload', () => {
  it('stores under an opaque path and saves the AI result as a draft for review', async () => {
    const { service, plans, storage, extractor } = setup();
    const res = await service.upload(auth, { buffer: PDF, size: PDF.length });

    expect(res.status).toBe('extracting');
    const [path, , mime] = storage.upload.mock.calls[0];
    expect(path).toMatch(new RegExp(`^plans/${userId.toString()}/[a-f0-9]{24}\.pdf$`));
    expect(mime).toBe('application/pdf');
    expect(extractor.extract).toHaveBeenCalledWith(PDF, 'application/pdf');

    await flush();
    const [filter, update] = plans.updateOne.mock.calls[0] as unknown as [
      Record<string, unknown>,
      { $set: Record<string, unknown> },
    ];
    expect(filter.status).toBe('extracting');
    expect(update.$set.status).toBe('review');
    expect((update.$set.issues as { code: string }[]).map((i) => i.code)).toEqual([
      'MISSING_TIME',
      'ALLERGY_CONFLICT',
    ]);
  });

  it('records a coded failure when extraction fails', async () => {
    const { service, plans, extractor } = setup();
    extractor.extract.mockRejectedValue(new ExtractionError('NOT_A_PLAN'));
    await service.upload(auth, { buffer: PDF, size: PDF.length });
    await flush();
    const update = (plans.updateOne.mock.calls[0] as unknown[])[1] as unknown as { $set: Record<string, unknown> };
    expect(update.$set).toEqual({ status: 'failed', failureCode: 'NOT_A_PLAN' });
  });

  it('rejects content that is not a PDF/JPEG/PNG before storing anything', async () => {
    const { service, storage } = setup();
    const html = Buffer.from('<html><body>hi</body></html>');
    await expect(service.upload(auth, { buffer: html, size: html.length })).rejects.toMatchObject({ status: 415 });
    expect(storage.upload).not.toHaveBeenCalled();
  });

  it('rejects images over 5 MB', async () => {
    const { service } = setup();
    const jpg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(16)]);
    await expect(service.upload(auth, { buffer: jpg, size: 6 * 1024 * 1024 })).rejects.toMatchObject({ status: 413 });
  });

  it.each([
    [{ storage: false }, 'STORAGE_NOT_CONFIGURED', 503],
    [{ ai: false }, 'AI_NOT_CONFIGURED', 503],
    [{ count: 20 }, 'UPLOAD_LIMIT', 429],
    [{ pending: 1 }, 'EXTRACTION_IN_PROGRESS', 409],
  ])('%o -> %s', async (opts, code, status) => {
    const { service, storage } = setup(opts);
    const err = await service.upload(auth, { buffer: PDF, size: PDF.length }).catch((e: unknown) => e);
    expect(err).toMatchObject({ status, response: expect.objectContaining({ code }) });
    expect(storage.upload).not.toHaveBeenCalled();
  });
});

describe('PlansService.createManual', () => {
  it('saves the typed plan as confirmed, with flags, and never calls storage or AI', async () => {
    const { service, plans, storage, extractor } = setup({ storage: false, ai: false });
    const res = await service.createManual(auth, {
      title: 'Typed',
      meals: [{ name: 'Snack', items: [{ name: 'Peanut butter', quantity: 15, unit: 'g' }] }],
    });
    const created = plans.create.mock.calls[0][0];
    expect(created).toMatchObject({ status: 'confirmed', title: 'Typed' });
    expect(created.source).toBeUndefined();
    expect(res.source).toBeNull();
    expect((created.issues as { code: string }[]).map((i) => i.code)).toEqual(['MISSING_TIME', 'ALLERGY_CONFLICT']);
    expect(storage.upload).not.toHaveBeenCalled();
    expect(extractor.extract).not.toHaveBeenCalled();
  });

  it('caps stored plans per user', async () => {
    const { service, plans } = setup({ count: 100 });
    await expect(
      service.createManual(auth, { title: 'x', meals: [{ name: 'a', items: [] }] }),
    ).rejects.toMatchObject({ status: 429 });
    expect(plans.create).not.toHaveBeenCalled();
  });
});

describe('PlansService.activate', () => {
  it('closes the previous active plan and starts the new one on the given day', async () => {
    const { service, plans } = setup();
    const doc = {
      _id: new Types.ObjectId(),
      status: 'confirmed',
      isActive: false,
      endedAt: new Date('2026-12-01'),
      meals: [],
      issues: [],
      aiWarnings: [],
      save: vi.fn(),
      createdAt: new Date(),
    } as Record<string, unknown>;
    (plans as Record<string, unknown>).findOne = vi.fn(() => exec(doc));
    plans.updateMany.mockReturnValue(undefined);
    await service.activate(auth, String(doc._id), '2026-12-18');
    expect(plans.updateMany).toHaveBeenCalledWith(
      { user: userId, isActive: true },
      { $set: { isActive: false, endedAt: expect.any(Date) } },
    );
    expect(doc).toMatchObject({ isActive: true, endedAt: null, cycleStart: '2026-12-18' });
    await expect(service.activate(auth, String(doc._id), '18/12/2026')).rejects.toMatchObject({ status: 400 });
  });
});
