import type { INestApplication } from '@nestjs/common';
import { getConnectionToken } from '@nestjs/mongoose';
import { Test } from '@nestjs/testing';
import { ConnectionStates } from 'mongoose';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { HealthController } from '../src/health/health.controller.js';
import { configureApp } from '../src/setup.js';

async function bootWith(readyState: number): Promise<INestApplication<App>> {
  const moduleRef = await Test.createTestingModule({
    controllers: [HealthController],
    providers: [{ provide: getConnectionToken(), useValue: { readyState } }],
  }).compile();
  const app = moduleRef.createNestApplication<INestApplication<App>>();
  configureApp(app, []);
  await app.init();
  return app;
}

describe('GET /api/v1/health (e2e)', () => {
  let app: INestApplication<App>;
  afterEach(async () => app?.close());

  it('returns ok with security headers when DB is connected', async () => {
    app = await bootWith(ConnectionStates.connected);
    const res = await request(app.getHttpServer()).get('/api/v1/health').expect(200);
    expect(res.body).toEqual({ status: 'ok', database: 'up' });
    expect(res.headers['strict-transport-security']).toContain('max-age=31536000');
    expect(res.headers['x-frame-options']).toBe('DENY');
    expect(res.headers['x-content-type-options']).toBe('nosniff');
    expect(res.headers['content-security-policy']).toContain("default-src 'none'");
    expect(res.headers['x-powered-by']).toBeUndefined();
  });

  it('returns 503 when DB is disconnected', async () => {
    app = await bootWith(ConnectionStates.disconnected);
    await request(app.getHttpServer()).get('/api/v1/health').expect(503);
  });

  it('serves nothing outside the versioned prefix', async () => {
    app = await bootWith(ConnectionStates.connected);
    await request(app.getHttpServer()).get('/health').expect(404);
  });
});

describe('response compression (e2e)', () => {
  it('compresses large JSON when the client accepts it, leaves small replies alone', async () => {
    const { Controller, Get } = await import('@nestjs/common');
    @Controller('big')
    class BigController {
      @Get() big() {
        return { items: Array.from({ length: 200 }, (_, i) => ({ name: `Food ${i}`, calories: i })) };
      }
    }
    const moduleRef = await Test.createTestingModule({
      controllers: [HealthController, BigController],
      providers: [{ provide: getConnectionToken(), useValue: { readyState: ConnectionStates.connected } }],
    }).compile();
    const app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app, []);
    await app.init();
    const big = await request(app.getHttpServer()).get('/api/v1/big').set('Accept-Encoding', 'gzip').expect(200);
    expect(big.headers['content-encoding']).toBe('gzip');
    expect(big.body.items).toHaveLength(200);
    const small = await request(app.getHttpServer()).get('/api/v1/health').set('Accept-Encoding', 'gzip').expect(200);
    expect(small.headers['content-encoding']).toBeUndefined();
    await app.close();
  });
});
