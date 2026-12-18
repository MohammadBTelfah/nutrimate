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
import { BodyReportsController } from '../src/body-reports/body-reports.controller.js';
import { BodyReportsService } from '../src/body-reports/body-reports.service.js';
import { configureApp } from '../src/setup.js';

const SB = 'https://proj.supabase.co';
const ID = 'a'.repeat(24);
const body = {
  visitDate: '2026-12-01',
  device: ' <b>InBody</b> ',
  measurements: [{ key: 'weight', value: 84.5 }, { key: 'other', label: 'Phase angle', value: 5.5, unit: '°' }],
};

describe('/api/v1/body-reports (e2e)', () => {
  let app: INestApplication<App>;
  let token: string;
  const service = {
    list: vi.fn(), get: vi.fn(), upload: vi.fn(), createManual: vi.fn(), retry: vi.fn(), confirm: vi.fn(), fileUrl: vi.fn(), remove: vi.fn(),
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
      controllers: [BodyReportsController],
      providers: [
        { provide: BodyReportsService, useValue: service },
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
    ['get', '/api/v1/body-reports'],
    ['post', '/api/v1/body-reports'],
    ['post', '/api/v1/body-reports/manual'],
    ['get', `/api/v1/body-reports/${ID}/file`],
  ] as const)('401 on %s %s without a token', async (method, path) => {
    await api()[method](path).expect(401);
  });

  it('manual entry is sanitized and tied to the token identity', async () => {
    await api().post('/api/v1/body-reports/manual').auth(token, { type: 'bearer' }).send(body).expect(201);
    const [user, dto] = service.createManual.mock.calls[0];
    expect(user.id).toBe('sb-user-1');
    expect(dto.device).toBe('bInBody/b');
  });

  it.each([
    ['no measurements', { measurements: [] }],
    ['unknown key', { measurements: [{ key: 'height', value: 180 }] }],
    ['bad date format', { visitDate: '01/12/2026' }],
    ['string value', { measurements: [{ key: 'weight', value: '84' }] }],
    ['ownership field', { user: 'x' }],
    ['operator injection', { device: { $ne: '' } }],
  ])('400 on %s', async (_, patch) => {
    await api().post(`/api/v1/body-reports/${ID}/confirm`).auth(token, { type: 'bearer' }).send({ ...body, ...patch }).expect(400);
    expect(service.confirm).not.toHaveBeenCalled();
  });

  it('upload passes the file buffer and returns 202', async () => {
    await api()
      .post('/api/v1/body-reports')
      .auth(token, { type: 'bearer' })
      .attach('file', Buffer.from('%PDF-1.7'), 'r.pdf')
      .expect(202);
    expect(service.upload.mock.calls[0][1].buffer.toString()).toBe('%PDF-1.7');
  });
});
