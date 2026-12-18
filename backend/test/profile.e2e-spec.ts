import type { INestApplication } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { Test } from '@nestjs/testing';
import { SignJWT, createLocalJWKSet, exportJWK, generateKeyPair, type CryptoKey } from 'jose';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { AuthGuard } from '../src/auth/auth.guard.js';
import { JWKS_RESOLVER, SupabaseJwtVerifier } from '../src/auth/supabase-jwt.verifier.js';
import { ProfilesController } from '../src/profiles/profiles.controller.js';
import { ProfilesService } from '../src/profiles/profiles.service.js';
import { configureApp } from '../src/setup.js';

const SB = 'https://proj.supabase.co';

const validBody = {
  fullName: '  Mohammad <b>  ',
  dateOfBirth: '1996-05-10',
  gender: 'male',
  heightCm: 178,
  weightKg: 85.5,
  targetWeightKg: 78,
  activityLevel: 'moderate',
  goal: 'lose',
  dietaryPreferences: ['halal', 'halal', ''],
  allergies: ['peanuts'],
  intolerances: [],
  medicalConditions: [],
  sleepTime: '23:30',
  wakeTime: '07:00',
};

describe('/api/v1/profile (e2e)', () => {
  let app: INestApplication<App>;
  let token: string;
  const service = { get: vi.fn(), upsert: vi.fn() };

  beforeAll(async () => {
    const kp = await generateKeyPair('ES256');
    const jwk = { ...(await exportJWK(kp.publicKey)), kid: 'k1', alg: 'ES256' };
    token = await sign(kp.privateKey);

    const moduleRef = await Test.createTestingModule({
      controllers: [ProfilesController],
      providers: [
        { provide: ProfilesService, useValue: service },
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
  beforeEach(() => vi.clearAllMocks());

  function sign(key: CryptoKey) {
    return new SignJWT({ role: 'authenticated' })
      .setProtectedHeader({ alg: 'ES256', kid: 'k1' })
      .setSubject('sb-user-1')
      .setIssuer(`${SB}/auth/v1`)
      .setAudience('authenticated')
      .setExpirationTime('1h')
      .sign(key);
  }

  it('401 without a token', async () => {
    await request(app.getHttpServer()).get('/api/v1/profile').expect(401);
    expect(service.get).not.toHaveBeenCalled();
  });

  it('401 with a forged token', async () => {
    const forged = await sign((await generateKeyPair('ES256')).privateKey);
    await request(app.getHttpServer()).get('/api/v1/profile').auth(forged, { type: 'bearer' }).expect(401);
  });

  it('GET uses the identity from the verified token', async () => {
    service.get.mockResolvedValue({ ok: true });
    await request(app.getHttpServer()).get('/api/v1/profile').auth(token, { type: 'bearer' }).expect(200);
    expect(service.get).toHaveBeenCalledWith({ id: 'sb-user-1', email: undefined });
  });

  it('PUT sanitizes input and passes a clean DTO', async () => {
    service.upsert.mockResolvedValue({ ok: true });
    await request(app.getHttpServer()).put('/api/v1/profile').auth(token, { type: 'bearer' }).send(validBody).expect(200);
    const dto = service.upsert.mock.calls[0][1];
    expect(service.upsert.mock.calls[0][0].id).toBe('sb-user-1');
    expect(dto.fullName).toBe('Mohammad b');
    expect(dto.dietaryPreferences).toEqual(['halal']);
  });

  it('PUT rejects client-supplied ownership fields', async () => {
    await request(app.getHttpServer())
      .put('/api/v1/profile')
      .auth(token, { type: 'bearer' })
      .send({ ...validBody, user: 'someone-else', userId: 'x' })
      .expect(400);
    expect(service.upsert).not.toHaveBeenCalled();
  });

  it.each([
    ['height out of range', { heightCm: 20 }],
    ['bad gender', { gender: 'x' }],
    ['bad time', { sleepTime: '25:00' }],
    ['too young', { dateOfBirth: '2020-01-01' }],
    ['string number', { weightKg: '80' }],
    ['injection object', { fullName: { $gt: '' } }],
  ])('PUT 400 on %s', async (_, patch) => {
    await request(app.getHttpServer())
      .put('/api/v1/profile')
      .auth(token, { type: 'bearer' })
      .send({ ...validBody, ...patch })
      .expect(400);
  });
});
