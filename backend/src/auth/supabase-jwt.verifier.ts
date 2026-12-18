import { Inject, Injectable, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { jwtVerify, type JWTVerifyGetKey } from 'jose';
import type { Env } from '../config/env.validation.js';

export interface AuthUser {
  /** Supabase user id (JWT `sub`). The ONLY trusted identity source. */
  id: string;
  email?: string;
}

export const JWKS_RESOLVER = Symbol('JWKS_RESOLVER');

@Injectable()
export class SupabaseJwtVerifier {
  private readonly issuer: string;

  constructor(
    @Inject(JWKS_RESOLVER) private readonly jwks: JWTVerifyGetKey,
    config: ConfigService<Env, true>,
  ) {
    this.issuer = `${config.get('SUPABASE_URL', { infer: true })}/auth/v1`;
  }

  async verify(token: string): Promise<AuthUser> {
    try {
      const { payload } = await jwtVerify(token, this.jwks, {
        issuer: this.issuer,
        audience: 'authenticated',
        algorithms: ['ES256', 'RS256'],
        clockTolerance: 5,
      });
      if (typeof payload.sub !== 'string' || payload.sub.length === 0) {
        throw new Error('missing sub');
      }
      if (payload.role !== 'authenticated') throw new Error('bad role');
      return {
        id: payload.sub,
        email: typeof payload.email === 'string' ? payload.email : undefined,
      };
    } catch {
      // Never echo verification details to clients.
      throw new UnauthorizedException();
    }
  }
}
