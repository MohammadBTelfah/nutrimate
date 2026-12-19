import { Logger, UnauthorizedException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { lastValueFrom, of } from 'rxjs';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { AuditInterceptor } from './audit.interceptor.js';
import { AuthGuard } from './auth.guard.js';

const ctx = (req: object) =>
  ({ switchToHttp: () => ({ getRequest: () => req }), getHandler: () => null, getClass: () => null }) as never;

describe('audit logging', () => {
  afterEach(() => vi.restoreAllMocks());

  it('logs rejected requests without the token', async () => {
    const warn = vi.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    const verifier = { verify: vi.fn().mockRejectedValue(new UnauthorizedException()) };
    const guard = new AuthGuard({ getAllAndOverride: () => false } as unknown as Reflector, verifier as never);

    await expect(guard.canActivate(ctx({ method: 'GET', path: '/api/v1/plans', headers: {} }))).rejects.toThrow();
    await expect(
      guard.canActivate(ctx({ method: 'GET', path: '/api/v1/plans', headers: { authorization: 'Bearer secret.tok.en' } })),
    ).rejects.toThrow();

    expect(warn.mock.calls.map((c) => c[0])).toEqual([
      '401 GET /api/v1/plans (no token)',
      '401 GET /api/v1/plans (invalid token)',
    ]);
    expect(JSON.stringify(warn.mock.calls)).not.toContain('secret');
  });

  it('logs successful deletions with the user id, and nothing else', async () => {
    const log = vi.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    const i = new AuditInterceptor();
    await lastValueFrom(i.intercept(ctx({ method: 'DELETE', path: '/api/v1/plans/abc', user: { id: 'u1' } }), { handle: () => of(null) }));
    await lastValueFrom(i.intercept(ctx({ method: 'GET', path: '/api/v1/plans', user: { id: 'u1' } }), { handle: () => of(null) }));
    expect(log.mock.calls.map((c) => c[0])).toEqual(['user=u1 DELETE /api/v1/plans/abc']);
  });
});
