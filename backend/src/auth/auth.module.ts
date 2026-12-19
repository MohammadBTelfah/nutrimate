import { Global, Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { APP_GUARD, APP_INTERCEPTOR } from '@nestjs/core';
import { createRemoteJWKSet } from 'jose';
import type { Env } from '../config/env.validation.js';
import { AuditInterceptor } from './audit.interceptor.js';
import { AuthGuard } from './auth.guard.js';
import { JWKS_RESOLVER, SupabaseJwtVerifier } from './supabase-jwt.verifier.js';

@Global()
@Module({
  providers: [
    {
      provide: JWKS_RESOLVER,
      inject: [ConfigService],
      // jose caches keys and refetches on unknown `kid` (key rotation).
      useFactory: (config: ConfigService<Env, true>) =>
        createRemoteJWKSet(
          new URL(`${config.get('SUPABASE_URL', { infer: true })}/auth/v1/.well-known/jwks.json`),
          { cooldownDuration: 30_000, cacheMaxAge: 600_000 },
        ),
    },
    SupabaseJwtVerifier,
    { provide: APP_GUARD, useClass: AuthGuard },
    { provide: APP_INTERCEPTOR, useClass: AuditInterceptor },
  ],
  exports: [SupabaseJwtVerifier],
})
export class AuthModule {}
