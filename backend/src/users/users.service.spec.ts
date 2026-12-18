import { describe, expect, it, vi } from 'vitest';
import { USER_CACHE_TTL_MS, UsersService } from './users.service.js';

function setup() {
  const findOneAndUpdate = vi.fn((q: { supabaseId: string }) => ({
    orFail: () => ({ exec: async () => ({ _id: `id-${q.supabaseId}` }) }),
  }));
  return { svc: new UsersService({ findOneAndUpdate } as never), findOneAndUpdate };
}

describe('UsersService.resolve cache', () => {
  it('asks the database once per user within the TTL', async () => {
    const { svc, findOneAndUpdate } = setup();
    const a = await svc.resolve({ id: 'u1', email: 'a@example.com' } as never);
    const b = await svc.resolve({ id: 'u1', email: 'a@example.com' } as never);
    expect(a).toBe(b);
    expect(findOneAndUpdate).toHaveBeenCalledTimes(1);
    await svc.resolve({ id: 'u2' } as never);
    expect(findOneAndUpdate).toHaveBeenCalledTimes(2);
  });

  it('goes back to the database after the TTL or when the email changes', async () => {
    const { svc, findOneAndUpdate } = setup();
    vi.useFakeTimers();
    await svc.resolve({ id: 'u1', email: 'a@example.com' } as never);
    await svc.resolve({ id: 'u1', email: 'b@example.com' } as never);
    expect(findOneAndUpdate).toHaveBeenCalledTimes(2);
    vi.advanceTimersByTime(USER_CACHE_TTL_MS + 1);
    await svc.resolve({ id: 'u1', email: 'b@example.com' } as never);
    expect(findOneAndUpdate).toHaveBeenCalledTimes(3);
    vi.useRealTimers();
  });
});
