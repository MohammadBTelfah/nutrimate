import { ConfigService } from '@nestjs/config';
import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { AppModule } from './app.module.js';
import type { Env } from './config/env.validation.js';
import { configureApp } from './setup.js';

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule, {
    bodyParser: true,
  });
  const config = app.get(ConfigService<Env, true>);

  app.useBodyParser('json', { limit: '1mb' });
  app.set('trust proxy', config.get('TRUST_PROXY_HOPS', { infer: true }));
  configureApp(app, config.get('CORS_ORIGINS', { infer: true }));
  app.enableShutdownHooks();

  await app.listen(config.get('PORT', { infer: true }));
}
await bootstrap();
