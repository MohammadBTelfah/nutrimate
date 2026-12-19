import {
  type CanActivate,
  type ExecutionContext,
  Injectable,
  Logger,
  SetMetadata,
  UnauthorizedException,
  createParamDecorator,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import type { Request } from 'express';
import { type AuthUser, SupabaseJwtVerifier } from './supabase-jwt.verifier.js';

const IS_PUBLIC = 'isPublic';
/** Opt a route out of authentication (default is: everything requires a JWT). */
export const Public = () => SetMetadata(IS_PUBLIC, true);

type AuthedRequest = Request & { user?: AuthUser };

@Injectable()
export class AuthGuard implements CanActivate {
  private readonly log = new Logger('Auth');

  constructor(
    private readonly reflector: Reflector,
    private readonly verifier: SupabaseJwtVerifier,
  ) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [
      ctx.getHandler(),
      ctx.getClass(),
    ]);
    if (isPublic) return true;

    const req = ctx.switchToHttp().getRequest<AuthedRequest>();
    const [scheme, token] = (req.headers.authorization ?? '').split(' ');
    if (scheme !== 'Bearer' || !token) {
      this.rejected(req, 'no token');
      throw new UnauthorizedException();
    }

    try {
      req.user = await this.verifier.verify(token);
    } catch (err) {
      this.rejected(req, 'invalid token');
      throw err;
    }
    return true;
  }

  /** Failed sign-ins are audited; never log the token, headers or body. */
  private rejected(req: Request, reason: string) {
    this.log.warn(`401 ${req.method} ${req.path} (${reason})`);
  }
}

/** Injects the verified user. Never read user ids from body/params. */
export const CurrentUser = createParamDecorator((_: unknown, ctx: ExecutionContext): AuthUser => {
  const user = ctx.switchToHttp().getRequest<AuthedRequest>().user;
  if (!user) throw new UnauthorizedException();
  return user;
});
