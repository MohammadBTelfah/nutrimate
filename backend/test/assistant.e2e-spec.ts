import type { INestApplication } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { Test } from '@nestjs/testing';
import { ThrottlerModule } from '@nestjs/throttler';
import { SignJWT, createLocalJWKSet, exportJWK, generateKeyPair } from 'jose';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { AssistantController } from '../src/assistant/assistant.controller.js';
import { AssistantService } from '../src/assistant/assistant.service.js';
import { AuthGuard } from '../src/auth/auth.guard.js';
import { JWKS_RESOLVER, SupabaseJwtVerifier } from '../src/auth/supabase-jwt.verifier.js';
import { configureApp } from '../src/setup.js';

const SB = 'https://proj.supabase.co';

describe('/api/v1/assistant (e2e)', () => {
  let app: INestApplication<App>;
  let token: string;
  const service = { mealPhoto: vi.fn(), chat: vi.fn(), insights: vi.fn(), explainReport: vi.fn() };
  const api = () => request(app.getHttpServer());

  beforeAll(async () => {
    const kp = await generateKeyPair('ES256');
    const jwk = { ...(await exportJWK(kp.publicKey)), kid: 'k1', alg: 'ES256' };
    token = await new SignJWT({ role: 'authenticated' })
      .setProtectedHeader({ alg: 'ES256', kid: 'k1' })
      .setSubject('sb-user-1')
      .setIssuer(`${SB}/auth/v1`)
      .setAudience('authenticated')
      .setExpirationTime('1h')
      .sign(kp.privateKey);
    const moduleRef = await Test.createTestingModule({
      imports: [ThrottlerModule.forRoot([{ ttl: 60_000, limit: 1000 }])],
      controllers: [AssistantController],
      providers: [
        { provide: AssistantService, useValue: service },
        { provide: ConfigService, useValue: { get: () => SB } },
        { provide: JWKS_RESOLVER, useValue: createLocalJWKSet({ keys: [jwk] }) },
        SupabaseJwtVerifier,
        { provide: APP_GUARD, useClass: AuthGuard },
      ],
    }).compile();
    app = moduleRef.createNestApplication();
    configureApp(app, []);
    await app.init();
  });
  afterAll(async () => app.close());
  beforeEach(() => {
    vi.clearAllMocks();
    Object.values(service).forEach((f) => f.mockResolvedValue({ ok: true }));
  });

  it.each(['meal-photo', 'chat', 'insights'])('%s requires sign-in', async (p) => {
    await api().post(`/api/v1/assistant/${p}`).expect(401);
  });

  it('chat validates the conversation', async () => {
    const ok = { messages: [{ role: 'user', content: 'Hi' }], date: '2026-12-17', time: '09:30', lang: 'ar' };
    await api().post('/api/v1/assistant/chat').auth(token, { type: 'bearer' }).send(ok).expect(200);
    expect(service.chat.mock.calls[0][0].id).toBe('sb-user-1');
    const bad = [
      { ...ok, messages: [] },
      { ...ok, messages: [{ role: 'system', content: 'x' }] },
      { ...ok, messages: [{ role: 'user', content: 'x'.repeat(2001) }] },
      { ...ok, messages: Array(21).fill({ role: 'user', content: 'x' }) },
      { ...ok, lang: 'fr' },
      { ...ok, date: '17/12/2026' },
      { ...ok, userId: 'other' },
    ];
    for (const b of bad) await api().post('/api/v1/assistant/chat').auth(token, { type: 'bearer' }).send(b).expect(400);
    expect(service.chat).toHaveBeenCalledTimes(1);
  });

  it('insights validates the day', async () => {
    await api().post('/api/v1/assistant/insights').auth(token, { type: 'bearer' }).send({ to: '2026-12-17', lang: 'en' }).expect(200);
    await api().post('/api/v1/assistant/insights').auth(token, { type: 'bearer' }).send({ to: 'x', lang: 'en' }).expect(400);
  });

  it('meal photo passes the file and language through', async () => {
    await api()
      .post('/api/v1/assistant/meal-photo?lang=en')
      .auth(token, { type: 'bearer' })
      .attach('file', Buffer.from([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]), 'p.jpg')
      .expect(200);
    expect(service.mealPhoto.mock.calls[0][2]).toBe('en');
    expect(service.mealPhoto.mock.calls[0][1].buffer.length).toBe(7);
  });

  it('explain takes the report id from the path and validates the language', async () => {
    const id = 'b'.repeat(24);
    await api().post(`/api/v1/assistant/body-report/${id}/explain`).auth(token, { type: 'bearer' }).send({ lang: 'ar' }).expect(200);
    expect(service.explainReport).toHaveBeenCalledWith({ id: 'sb-user-1', email: undefined }, id, 'ar');
    await api().post(`/api/v1/assistant/body-report/${id}/explain`).auth(token, { type: 'bearer' }).send({ lang: 'xx' }).expect(400);
  });
});
