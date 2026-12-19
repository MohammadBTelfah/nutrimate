import { type CallHandler, type ExecutionContext, Injectable, Logger, type NestInterceptor } from '@nestjs/common';
import type { Request } from 'express';
import { type Observable, tap } from 'rxjs';
import type { AuthUser } from './supabase-jwt.verifier.js';

/**
 * Audit trail for deletions: who (Supabase user id) removed what (route + id).
 * Logs only after success, and never the request body.
 */
@Injectable()
export class AuditInterceptor implements NestInterceptor {
  private readonly log = new Logger('Audit');

  intercept(ctx: ExecutionContext, next: CallHandler): Observable<unknown> {
    const req = ctx.switchToHttp().getRequest<Request & { user?: AuthUser }>();
    if (req.method !== 'DELETE') return next.handle();
    return next.handle().pipe(tap(() => this.log.log(`user=${req.user?.id ?? '-'} DELETE ${req.path}`)));
  }
}
