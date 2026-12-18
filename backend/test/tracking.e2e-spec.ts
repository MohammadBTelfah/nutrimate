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
import { DashboardController } from '../src/dashboard/dashboard.module.js';
import { DashboardService } from '../src/dashboard/dashboard.service.js';
import { FoodsController } from '../src/foods/foods.controller.js';
import { FoodsService } from '../src/foods/foods.service.js';
import { MealLogsController } from '../src/meal-logs/meal-logs.controller.js';
import { MealLogsService } from '../src/meal-logs/meal-logs.service.js';
import { MeasurementsController } from '../src/measurements/measurements.module.js';
import { MeasurementsService } from '../src/measurements/measurements.service.js';
import { configureApp } from '../src/setup.js';
import { WaterController } from '../src/water/water.controller.js';
import { WaterService } from '../src/water/water.service.js';

const SB = 'https://proj.supabase.co';
const mock = <T extends string>(...names: T[]) => Object.fromEntries(names.map((n) => [n, vi.fn()])) as Record<T, ReturnType<typeof vi.fn>>;

describe('tracking API (e2e)', () => {
  let app: INestApplication<App>;
  let token: string;
  const foods = mock('search', 'createCustom', 'deleteCustom', 'listSaved', 'createSaved', 'deleteSaved');
  const logs = mock('day', 'save', 'update', 'remove');
  const water = mock('day', 'history', 'add', 'setGoal', 'remove');
  const dashboard = mock('get');
  const measurements = mock('create', 'remove', 'series');
  const api = () => request(app.getHttpServer());
  const auth = { type: 'bearer' as const };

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
      controllers: [FoodsController, MealLogsController, WaterController, DashboardController, MeasurementsController],
      providers: [
        { provide: FoodsService, useValue: foods },
        { provide: MealLogsService, useValue: logs },
        { provide: WaterService, useValue: water },
        { provide: DashboardService, useValue: dashboard },
        { provide: MeasurementsService, useValue: measurements },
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
    for (const s of [foods, logs, water, dashboard, measurements]) Object.values(s).forEach((f) => f.mockResolvedValue({ ok: true }));
  });

  it.each([
    ['get', '/api/v1/foods'],
    ['post', '/api/v1/meal-logs'],
    ['get', '/api/v1/water?date=2026-12-01'],
    ['put', '/api/v1/water/goal'],
    ['get', '/api/v1/dashboard?date=2026-12-01'],
  ] as const)('401 on %s %s without a token', async (method, path) => {
    await api()[method](path).expect(401);
  });

  const log = { date: '2026-12-01', status: 'eaten', name: 'Lunch', items: [{ name: 'Rice', amount: 150, foodId: 'a'.repeat(24) }] };

  it('meal log is sanitized and tied to the token identity', async () => {
    await api().post('/api/v1/meal-logs').auth(token, auth).send({ ...log, name: '<b>Lunch</b>' }).expect(201);
    const [user, dto] = logs.save.mock.calls[0];
    expect(user.id).toBe('sb-user-1');
    expect(dto.name).toBe('bLunch/b');
  });

  it.each([
    ['bad status', { status: 'maybe' }],
    ['bad date', { date: '1/12/2026' }],
    ['bad time', { time: '25:00' }],
    ['bad planMealId', { planMealId: 'x' }],
    ['negative calories', { items: [{ name: 'x', calories: -5 }] }],
    ['string amount', { items: [{ name: 'x', amount: '100' }] }],
    ['too many items', { items: Array.from({ length: 41 }, () => ({ name: 'x' })) }],
    ['ownership field', { user: 'x' }],
    ['operator injection', { name: { $ne: '' } }],
  ])('meal log 400 on %s', async (_, patch) => {
    await api().post('/api/v1/meal-logs').auth(token, auth).send({ ...log, ...patch }).expect(400);
    expect(logs.save).not.toHaveBeenCalled();
  });

  it.each([
    ['zero ml', { date: '2026-12-01', ml: 0 }],
    ['huge ml', { date: '2026-12-01', ml: 9000 }],
    ['fraction', { date: '2026-12-01', ml: 2.5 }],
  ])('water 400 on %s', async (_, body) => {
    await api().post('/api/v1/water').auth(token, auth).send(body).expect(400);
  });

  it('water goal accepts null (no goal) and rejects tiny goals', async () => {
    await api().put('/api/v1/water/goal').auth(token, auth).send({ goalMl: null }).expect(200);
    expect(water.setGoal.mock.calls[0][1]).toBeNull();
    await api().put('/api/v1/water/goal').auth(token, auth).send({ goalMl: 10 }).expect(400);
  });

  it('custom food validation', async () => {
    await api().post('/api/v1/foods').auth(token, auth).send({ name: 'Bar', servingAmount: 1, servingUnit: 'piece', calories: 200 }).expect(201);
    await api().post('/api/v1/foods').auth(token, auth).send({ name: 'Bar', servingAmount: 1, servingUnit: 'bucket' }).expect(400);
    await api().post('/api/v1/foods').auth(token, auth).send({ name: 'Bar', servingAmount: 0, servingUnit: 'g' }).expect(400);
  });

  it('food search passes the query through', async () => {
    await api().get('/api/v1/foods?q=منسف').auth(token, auth).expect(200);
    expect(foods.search.mock.calls[0][1]).toBe('منسف');
  });

  const entry = { type: 'weight', value: 84.5, unit: 'kg', date: '2026-12-01', source: 'home', note: '<i>after gym</i>' };

  it('measurement is sanitized and tied to the token', async () => {
    await api().post('/api/v1/measurements').auth(token, auth).send(entry).expect(201);
    const [user, dto] = measurements.create.mock.calls[0];
    expect(user.id).toBe('sb-user-1');
    expect(dto.note).toBe('iafter gym/i');
  });

  it.each([
    ['unknown type', { type: 'height' }],
    ['unknown unit', { unit: 'stone' }],
    ['unknown source', { source: 'internet' }],
    ['string value', { value: '84' }],
    ['bad date', { date: '01/12/2026' }],
    ['ownership field', { user: 'x' }],
  ])('measurement 400 on %s', async (_, patch) => {
    await api().post('/api/v1/measurements').auth(token, auth).send({ ...entry, ...patch }).expect(400);
    expect(measurements.create).not.toHaveBeenCalled();
  });

  it('series requires a token and passes metric/from', async () => {
    await api().get('/api/v1/measurements/series?metric=weight').expect(401);
    await api().get('/api/v1/measurements/series?metric=weight&from=2026-09-01').auth(token, auth).expect(200);
    expect(measurements.series.mock.calls[0].slice(1)).toEqual(['weight', '2026-09-01']);
  });
});
