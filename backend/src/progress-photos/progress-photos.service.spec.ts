import { Types } from 'mongoose';
import { ProgressPhotosService } from './progress-photos.service.js';

const userId = new Types.ObjectId();
const exec = <T>(v: T) => ({ exec: vi.fn().mockResolvedValue(v) });
const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(64)]);
const pdf = Buffer.concat([Buffer.from('%PDF-1.7\n'), Buffer.alloc(64)]);

function setup(count = 0) {
  const photos = {
    countDocuments: vi.fn(() => exec(count)),
    create: vi.fn(async (d: { _id: Types.ObjectId; date: string }) => d),
    findOneAndDelete: vi.fn((_q: unknown) => exec(null)),
  };
  const storage = { configured: true, upload: vi.fn(), signedUrl: vi.fn(async () => 'https://signed'), remove: vi.fn(async () => undefined) };
  const users = { resolve: vi.fn().mockResolvedValue({ _id: userId }) };
  return { svc: new ProgressPhotosService(photos as never, storage as never, users as never), photos, storage };
}

describe('ProgressPhotosService', () => {
  it('stores an image under the user folder and returns a signed link (no path)', async () => {
    const { svc, storage } = setup();
    const r = await svc.upload({ id: 'sb' }, { buffer: png, size: png.length }, '2026-12-18');
    expect(storage.upload.mock.calls[0][0]).toMatch(new RegExp(`^progress-photos/${userId.toString()}/[a-f0-9]{24}\.png$`));
    expect(r).toEqual({ id: expect.any(String), date: '2026-12-18', url: 'https://signed' });
  });

  it('rejects PDFs, bad dates and too many photos', async () => {
    await expect(setup().svc.upload({ id: 'sb' }, { buffer: pdf, size: pdf.length }, '2026-12-18')).rejects.toMatchObject({ status: 415 });
    await expect(setup().svc.upload({ id: 'sb' }, { buffer: png, size: png.length }, 'today')).rejects.toMatchObject({ status: 400 });
    await expect(setup(300).svc.upload({ id: 'sb' }, { buffer: png, size: png.length }, '2026-12-18')).rejects.toMatchObject({ status: 429 });
  });

  it("can't delete another user's photo", async () => {
    const { svc, photos } = setup();
    await expect(svc.remove({ id: 'sb' }, new Types.ObjectId().toString())).rejects.toMatchObject({ status: 404 });
    expect(photos.findOneAndDelete.mock.calls[0][0]).toMatchObject({ user: userId });
  });
});
