import { Injectable, UnauthorizedException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import type { Model } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { User, type UserDocument } from './user.schema.js';

/** How long a resolved user is reused before the database is asked again. */
export const USER_CACHE_TTL_MS = 10 * 60_000;
export const USER_CACHE_MAX = 5_000;

@Injectable()
export class UsersService {
  /**
   * Every request resolves its user; without this each one paid a database write first.
   * Per process, bounded, short-lived; keyed by the verified Supabase id only.
   */
  private readonly cache = new Map<string, { doc: UserDocument; email?: string; until: number }>();

  constructor(@InjectModel(User.name) private readonly users: Model<User>) {}

  /** Idempotent: returns the local user for a verified Supabase identity. */
  async resolve(auth: AuthUser): Promise<UserDocument> {
    const now = Date.now();
    const hit = this.cache.get(auth.id);
    if (hit && hit.until > now && hit.email === auth.email) return hit.doc;

    const doc = await this.users
      .findOneAndUpdate(
        { supabaseId: auth.id, deletedAt: { $exists: false } },
        { $setOnInsert: { supabaseId: auth.id }, ...(auth.email ? { $set: { email: auth.email } } : {}) },
        { upsert: true, new: true, runValidators: true },
      )
      .orFail()
      .exec()
      .catch((err: { code?: number }) => {
        // Duplicate id: this account was deleted, and the token was issued before that.
        if (err.code === 11000) throw new UnauthorizedException();
        throw err;
      });
    this.cache.delete(auth.id);
    if (this.cache.size >= USER_CACHE_MAX) this.cache.delete(this.cache.keys().next().value!);
    this.cache.set(auth.id, { doc, email: auth.email, until: now + USER_CACHE_TTL_MS });
    return doc;
  }

  /** Makes the next request ask the database again. */
  forget(supabaseId: string) {
    this.cache.delete(supabaseId);
  }
}
