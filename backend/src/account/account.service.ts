import { Injectable, Logger, type OnApplicationBootstrap, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectConnection, InjectModel } from '@nestjs/mongoose';
import { type SupabaseClient, createClient } from '@supabase/supabase-js';
import type { Connection, Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import type { Env } from '../config/env.validation.js';
import { FileStorageService, USER_FILE_FOLDERS } from '../storage/file-storage.service.js';
import { User, type UserDocument } from '../users/user.schema.js';
import { UsersService } from '../users/users.service.js';

/** A deleted user's bare id stays this long, so sign-in tokens issued before the deletion can't bring the account back. */
const KEEP_ID_MS = 24 * 60 * 60_000;

@Injectable()
export class AccountService implements OnApplicationBootstrap {
  private readonly log = new Logger(AccountService.name);
  private readonly supabase: SupabaseClient | null;

  constructor(
    @InjectConnection() private readonly db: Connection,
    @InjectModel(User.name) private readonly model: Model<User>,
    private readonly users: UsersService,
    private readonly storage: FileStorageService,
    config: ConfigService<Env, true>,
  ) {
    const key = config.get('SUPABASE_SECRET_KEY', { infer: true });
    this.supabase = key
      ? createClient(config.get('SUPABASE_URL', { infer: true }), key, {
          auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
        })
      : null;
  }

  onApplicationBootstrap() {
    void this.finishOld();
  }

  /** Permanently deletes the caller's files, records and sign-in. */
  async remove(auth: AuthUser): Promise<void> {
    if (!this.supabase) throw new ServiceUnavailableException({ code: 'ACCOUNT_DELETE_UNAVAILABLE' });
    const user = await this.users.resolve(auth);
    // From here other requests of this user are refused, so nothing new is saved while deleting.
    await this.model.updateOne({ _id: user._id }, { $set: { deletedAt: new Date() } }).exec();
    this.users.forget(auth.id);
    try {
      await this.erase(user);
    } catch {
      this.log.error('Account deletion did not finish');
      // Unlocked again so the user can retry; every step can be repeated.
      await this.model.updateOne({ _id: user._id }, { $unset: { deletedAt: 1 } }).exec();
      throw new ServiceUnavailableException({ code: 'ACCOUNT_DELETE_FAILED' });
    }
    void this.finishOld();
  }

  /** Repeatable. The sign-in goes last: while it exists, a failed deletion can be retried. */
  private async erase(user: Pick<UserDocument, '_id' | 'supabaseId'>) {
    for (const folder of USER_FILE_FOLDERS) await this.storage.removeFolder(`${folder}/${user._id.toString()}`);
    await this.eraseRecords(user._id);
    const { error } = await this.supabase!.auth.admin.deleteUser(user.supabaseId);
    if (error && error.code !== 'user_not_found') throw error;
    await this.model.updateOne({ _id: user._id }, { $unset: { email: 1 } }).exec();
  }

  /** Covers every collection that belongs to a user, including ones added later. */
  private async eraseRecords(id: Types.ObjectId) {
    for (const model of Object.values(this.db.models)) {
      for (const field of ['user', 'owner']) {
        if (model.schema.path(field)) await model.deleteMany({ [field]: id }).exec();
      }
    }
  }

  /** Drops ids whose waiting time is over, first repeating the deletion in case it was cut short. */
  private async finishOld() {
    if (!this.supabase) return;
    try {
      const old = await this.model.find({ deletedAt: { $lt: new Date(Date.now() - KEEP_ID_MS) } }).limit(100).exec();
      for (const user of old) {
        await this.erase(user);
        await this.model.deleteOne({ _id: user._id }).exec();
      }
    } catch {
      this.log.warn('Could not finish old account deletions');
    }
  }
}
