import { BadRequestException, ConflictException } from '@nestjs/common';
import { Types } from 'mongoose';
import { FastingService } from './fasting.service.js';

const userId = new Types.ObjectId();
const users = { resolve: vi.fn().mockResolvedValue({ _id: userId }) };
const auth = { id: 'sb-1' };
const now = new Date('2026-12-17T20:00:00Z');

function service(model: Record<string, unknown>) {
  return new FastingService(model as never, users as never);
}

describe('FastingService', () => {
  it('starts now by default and rejects starts in the future or >48 h ago', async () => {
    const create = vi.fn(async (d: Record<string, unknown>) => ({ toObject: () => ({ _id: new Types.ObjectId(), ...d }) }));
    const s = service({ create });
    const r = await s.start(auth, { targetHours: 16 }, now);
    expect(r).toMatchObject({ startedAt: now.toISOString(), targetHours: 16, endedAt: null });
    expect(create.mock.calls[0][0]).toMatchObject({ user: userId });
    await expect(s.start(auth, { targetHours: 16, startedAt: '2026-12-17T21:00:00Z' }, now)).rejects.toBeInstanceOf(BadRequestException);
    await expect(s.start(auth, { targetHours: 16, startedAt: '2026-12-15T19:00:00Z' }, now)).rejects.toBeInstanceOf(BadRequestException);
  });

  it('a second running fast is a conflict', async () => {
    const s = service({ create: vi.fn().mockRejectedValue(Object.assign(new Error('dup'), { code: 11000 })) });
    await expect(s.start(auth, { targetHours: 16 }, now)).rejects.toBeInstanceOf(ConflictException);
  });

  it('ends only the user\'s own running fast, after it started', async () => {
    const doc = { _id: new Types.ObjectId(), startedAt: new Date('2026-12-17T04:00:00Z'), targetHours: 16, endedAt: null as Date | null, save: vi.fn(), toObject() { return this; } };
    const findOne = vi.fn().mockReturnValue({ exec: () => Promise.resolve(doc) });
    const s = service({ findOne });
    await expect(s.end(auth, doc._id.toString(), { endedAt: '2026-12-17T03:00:00Z' }, now)).rejects.toBeInstanceOf(BadRequestException);
    const r = await s.end(auth, doc._id.toString(), {}, now);
    expect(r.endedAt).toBe(now.toISOString());
    expect(findOne.mock.calls[0][0]).toEqual({ _id: doc._id.toString(), user: userId });
    await expect(s.end(auth, doc._id.toString(), {}, now)).rejects.toBeInstanceOf(ConflictException);
  });
});
