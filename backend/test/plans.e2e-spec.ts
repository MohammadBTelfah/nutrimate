import type { INestApplication } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { Test } from '@nestjs/testing';
import { ThrottlerModule } from '@nestjs/throttler';
import { SignJWT, createLocalJWKSet, exportJWK, generateKeyPair } from 'jose';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { AuthGuard } from '../src/auth/auth.guard.js';
import { JWKS_RESOLVER, SupabaseJwtVerifier } from '../src/auth/supabase-jwt.verifier.js';
import { PlansController } from '../src/plans/plans.controller.js';
import { PlansService } from '../src/plans/plans.service.js';
import { configureApp } from '../src/setup.js';

const SB = 'https://proj.supabase.co';
const ID = 'a'.repeat(24);

const confirmBody = {
  title: ' <i>Plan A</i> ',
  meals: [
    { name: 'Breakfast', time: '08:00', items: [{ name: 'Oats', quantity: 40, unit: 'g' }], calories: 300 },
  ],
  activate: true,
};

describe('/api/v1/plans (e2e)', () => {
  let app: INestApplication<App>;
  let token: string;
  const service = {
    list: vi.fn(),
    active: vi.fn(),
    get: vi.fn(),
    upload: vi.fn(),
    retry: vi.fn(),
    createManual: vi.fn(),
    confirm: vi.fn(),
    activate: vi.fn(),
    updateSchedule: vi.fn(),
    updateCycle: vi.fn(),
    fileUrl: vi.fn(),
    remove: vi.fn(),
  };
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
      controllers: [PlansController],
      providers: [
        { provide: PlansService, useValue: service },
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

  it.each([
    ['get', '/api/v1/plans'],
    ['get', `/api/v1/plans/${ID}`],
    ['post', '/api/v1/plans'],
    ['post', `/api/v1/plans/${ID}/confirm`],
    ['get', `/api/v1/plans/${ID}/file`],
  ] as const)('401 on %s %s without a token', async (method, path) => {
    await api()[method](path).expect(401);
    Object.values(service).forEach((f) => expect(f).not.toHaveBeenCalled());
  });

  it('identity comes from the token, never the request', async () => {
    await api().get(`/api/v1/plans/${ID}?user=other`).auth(token, { type: 'bearer' }).expect(200);
    expect(service.get).toHaveBeenCalledWith({ id: 'sb-user-1', email: undefined }, ID);
  });

  it('upload passes the multipart file buffer and returns 202', async () => {
    await api()
      .post('/api/v1/plans')
      .auth(token, { type: 'bearer' })
      .attach('file', Buffer.from('%PDF-1.7 test'), { filename: 'x.pdf', contentType: 'application/pdf' })
      .expect(202);
    const file = service.upload.mock.calls[0][1];
    expect(file.buffer.toString()).toBe('%PDF-1.7 test');
  });

  it('upload rejects extra form fields', async () => {
    await api()
      .post('/api/v1/plans')
      .auth(token, { type: 'bearer' })
      .field('userId', 'someone')
      .attach('file', Buffer.from('%PDF-1.7'), 'x.pdf')
      .expect((r) => expect(r.status).toBeGreaterThanOrEqual(400));
    expect(service.upload).not.toHaveBeenCalled();
  });

  it('confirm sanitizes and validates the reviewed plan', async () => {
    await api().post(`/api/v1/plans/${ID}/confirm`).auth(token, { type: 'bearer' }).send(confirmBody).expect(200);
    const dto = service.confirm.mock.calls[0][2];
    expect(dto.title).toBe('iPlan A/i');
    expect(dto.meals[0].items[0]).toMatchObject({ name: 'Oats', quantity: 40, unit: 'g' });
  });

  it.each([
    ['no meals', { meals: [] }],
    ['bad time', { meals: [{ ...confirmBody.meals[0], time: '8am' }] }],
    ['negative kcal', { meals: [{ ...confirmBody.meals[0], calories: -1 }] }],
    ['string quantity', { meals: [{ ...confirmBody.meals[0], items: [{ name: 'x', quantity: '1' }] }] }],
    ['ownership field', { user: 'other' }],
    ['status field', { status: 'confirmed' }],
    ['operator injection', { title: { $ne: '' } }],
  ])('confirm 400 on %s', async (_, patch) => {
    await api()
      .post(`/api/v1/plans/${ID}/confirm`)
      .auth(token, { type: 'bearer' })
      .send({ ...confirmBody, ...patch })
      .expect(400);
    expect(service.confirm).not.toHaveBeenCalled();
  });

  it('schedule validates meal ids and times', async () => {
    await api()
      .put(`/api/v1/plans/${ID}/schedule`)
      .auth(token, { type: 'bearer' })
      .send({ meals: [{ mealId: 'b'.repeat(24), time: '09:30' }, { mealId: 'c'.repeat(24), time: null }] })
      .expect(200);
    await api()
      .put(`/api/v1/plans/${ID}/schedule`)
      .auth(token, { type: 'bearer' })
      .send({ meals: [{ mealId: 'nope', time: '09:30' }] })
      .expect(400);
    await api()
      .put(`/api/v1/plans/${ID}/schedule`)
      .auth(token, { type: 'bearer' })
      .send({ meals: [{ mealId: 'b'.repeat(24), time: '24:00' }] })
      .expect(400);
    expect(service.updateSchedule).toHaveBeenCalledTimes(1);
  });

  it('manual plan uses the confirm rules and the token identity', async () => {
    await api().post('/api/v1/plans/manual').auth(token, { type: 'bearer' }).send(confirmBody).expect(201);
    expect(service.createManual.mock.calls[0][0].id).toBe('sb-user-1');
    expect(service.createManual.mock.calls[0][1].title).toBe('iPlan A/i');
    await api()
      .post('/api/v1/plans/manual')
      .auth(token, { type: 'bearer' })
      .send({ ...confirmBody, meals: [] })
      .expect(400);
    await api().post('/api/v1/plans/manual').send(confirmBody).expect(401);
    expect(service.createManual).toHaveBeenCalledTimes(1);
  });

  it('weekly plans: meal day 1–7 and a cycle start date are validated', async () => {
    const weekly = { ...confirmBody, cycleStart: '2026-12-15', meals: [{ ...confirmBody.meals[0], day: 7 }] };
    await api().post('/api/v1/plans/manual').auth(token, { type: 'bearer' }).send(weekly).expect(201);
    for (const day of [0, 8, 1.5]) {
      await api()
        .post('/api/v1/plans/manual')
        .auth(token, { type: 'bearer' })
        .send({ ...weekly, meals: [{ ...confirmBody.meals[0], day }] })
        .expect(400);
    }
    await api().put(`/api/v1/plans/${ID}/cycle`).auth(token, { type: 'bearer' }).send({ start: '2026-12-15' }).expect(200);
    await api().put(`/api/v1/plans/${ID}/cycle`).auth(token, { type: 'bearer' }).send({ start: '15/12/2026' }).expect(400);
    await api().put(`/api/v1/plans/${ID}/cycle`).send({ start: '2026-12-15' }).expect(401);
    expect(service.updateCycle).toHaveBeenCalledTimes(1);
  });

  it('delete returns 204', async () => {
    await api().delete(`/api/v1/plans/${ID}`).auth(token, { type: 'bearer' }).expect(204);
  });
});
