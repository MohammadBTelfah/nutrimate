import { Injectable, Logger, type OnModuleInit, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { type SupabaseClient, createClient } from '@supabase/supabase-js';
import type { Env } from '../config/env.validation.js';
import { UPLOAD_MIME_TYPES } from './file-signature.js';

/**
 * One private Supabase Storage bucket for all user files (plans, body reports...),
 * foldered by purpose. Files are only reachable through short-lived signed URLs.
 */
@Injectable()
export class FileStorageService implements OnModuleInit {
  private readonly log = new Logger(FileStorageService.name);
  private readonly client: SupabaseClient | null;
  private readonly bucket: string;
  private readonly maxMb: number;

  constructor(config: ConfigService<Env, true>) {
    const key = config.get('SUPABASE_SECRET_KEY', { infer: true });
    this.bucket = config.get('SUPABASE_STORAGE_BUCKET', { infer: true });
    this.maxMb = config.get('PLAN_MAX_UPLOAD_MB', { infer: true });
    this.client = key
      ? createClient(config.get('SUPABASE_URL', { infer: true }), key, {
          auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
        })
      : null;
  }

  get configured() {
    return this.client !== null;
  }

  async onModuleInit() {
    if (!this.client) {
      this.log.warn('SUPABASE_SECRET_KEY not set: file uploads are disabled');
      return;
    }
    try {
      const { data } = await this.client.storage.getBucket(this.bucket);
      if (data) {
        if (data.public) this.log.error(`Bucket "${this.bucket}" is public; make it private`);
        return;
      }
      const { error } = await this.client.storage.createBucket(this.bucket, {
        public: false,
        fileSizeLimit: `${this.maxMb}MB`,
        allowedMimeTypes: [...UPLOAD_MIME_TYPES],
      });
      if (error) this.log.error(`Could not create bucket "${this.bucket}": ${error.message}`);
      else this.log.log(`Created private bucket "${this.bucket}"`);
    } catch {
      this.log.error('Storage unreachable at startup');
    }
  }

  private storage() {
    if (!this.client) throw new ServiceUnavailableException({ code: 'STORAGE_NOT_CONFIGURED' });
    return this.client.storage.from(this.bucket);
  }

  async upload(path: string, body: Buffer, contentType: string) {
    const { error } = await this.storage().upload(path, body, { contentType, upsert: false });
    if (error) throw new ServiceUnavailableException({ code: 'STORAGE_ERROR' });
  }

  async download(path: string): Promise<Buffer> {
    const { data, error } = await this.storage().download(path);
    if (error || !data) throw new ServiceUnavailableException({ code: 'STORAGE_ERROR' });
    return Buffer.from(await data.arrayBuffer());
  }

  async signedUrl(path: string, seconds = 300): Promise<string> {
    const { data, error } = await this.storage().createSignedUrl(path, seconds);
    if (error || !data) throw new ServiceUnavailableException({ code: 'STORAGE_ERROR' });
    return data.signedUrl;
  }

  async remove(path: string) {
    if (!this.client) return;
    const { error } = await this.storage().remove([path]);
    if (error) this.log.warn('Could not remove a stored file');
  }
}
