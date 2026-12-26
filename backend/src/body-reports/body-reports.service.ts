import {
  BadRequestException,
  ConflictException,
  HttpException,
  HttpStatus,
  Injectable,
  Logger,
  NotFoundException,
  type OnModuleInit,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import { DOCUMENT_MODEL, DocumentAiService, ExtractionError } from '../ai/document-ai.service.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import type { Env } from '../config/env.validation.js';
import { type UploadMimeType, extensionFor } from '../storage/file-signature.js';
import { FileStorageService } from '../storage/file-storage.service.js';
import { type UploadedFileLike, validateUpload } from '../storage/upload-validation.js';
import { UsersService } from '../users/users.service.js';
import { BodyReport, type BodyReportDocument } from './body-report.schema.js';
import { HealthProfile } from '../profiles/health-profile.schema.js';
import type { ConfirmReportDto } from './dto/confirm-report.dto.js';
import { BODY_SYSTEM_PROMPT, BodyExtractionSchema, normalizeBodyExtraction } from './extraction.schema.js';
import { canonicalize, diffCorrections, validateMeasurements } from './metrics.js';

export const DAILY_REPORT_UPLOADS = 20;
export const MAX_REPORT_ATTEMPTS = 3;
export const MAX_REPORTS = 300;
const STALE_EXTRACTION_MS = 15 * 60_000;

const ymd = (d?: Date) => (d ? d.toISOString().slice(0, 10) : null);

@Injectable()
export class BodyReportsService implements OnModuleInit {
  private readonly log = new Logger(BodyReportsService.name);
  private readonly maxBytes: number;

  constructor(
    @InjectModel(BodyReport.name) private readonly reports: Model<BodyReport>,
    private readonly users: UsersService,
    private readonly storage: FileStorageService,
    private readonly ai: DocumentAiService,
    config: ConfigService<Env, true>,
    @InjectModel(HealthProfile.name) private readonly profiles: Model<HealthProfile>,
  ) {
    this.maxBytes = config.get('PLAN_MAX_UPLOAD_MB', { infer: true }) * 1024 * 1024;
  }

  async onModuleInit() {
    try {
      await this.reports.updateMany(
        { status: 'extracting', updatedAt: { $lt: new Date(Date.now() - STALE_EXTRACTION_MS) } },
        { $set: { status: 'failed', failureCode: 'INTERRUPTED' } },
      );
    } catch {
      this.log.warn('Could not sweep stale extractions');
    }
  }

  /** Confirmed visits by date (newest first), then drafts/failed by upload time. */
  async list(auth: AuthUser) {
    const user = await this.users.resolve(auth);
    const docs = await this.reports
      .find({ user: user._id })
      .sort({ visitDate: -1, createdAt: -1 })
      .limit(MAX_REPORTS)
      .exec();
    return docs.map((d) => this.toResponse(d));
  }

  async get(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    return this.toResponse(await this.owned(user._id, id));
  }

  async upload(auth: AuthUser, file: UploadedFileLike | undefined) {
    const mime = validateUpload(file, this.maxBytes);
    this.assertConfigured();
    const user = await this.users.resolve(auth);
    await this.assertQuota(user._id, true);
    const id = new Types.ObjectId();
    const path = `body-reports/${user._id.toString()}/${id.toString()}.${extensionFor(mime)}`;
    await this.storage.upload(path, file!.buffer, mime);
    const doc = await this.reports.create({
      _id: id,
      user: user._id,
      status: 'extracting',
      source: { path, mimeType: mime, size: file!.size },
      attempts: 1,
    });
    void this.runExtraction(doc._id, file!.buffer, mime);
    return this.toResponse(doc);
  }

  async retry(auth: AuthUser, id: string) {
    this.assertConfigured();
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status !== 'failed' || !doc.source) throw new ConflictException({ code: 'REPORT_NOT_FAILED' });
    if (doc.attempts >= MAX_REPORT_ATTEMPTS) throw new HttpException({ code: 'RETRY_LIMIT' }, HttpStatus.TOO_MANY_REQUESTS);
    await this.assertQuota(user._id, false);
    const source = doc.source;
    const file = await this.storage.download(source.path);
    doc.set({ status: 'extracting', failureCode: undefined, attempts: doc.attempts + 1 });
    await doc.save();
    void this.runExtraction(doc._id, file, source.mimeType as UploadMimeType);
    return this.toResponse(doc);
  }

  /** Save the user-reviewed measurements of an uploaded report. */
  async confirm(auth: AuthUser, id: string, dto: ConfirmReportDto) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status !== 'review') throw new ConflictException({ code: 'REPORT_NOT_IN_REVIEW' });
    const { visitDate, measurements } = this.checked(dto);
    doc.set({
      status: 'confirmed',
      visitDate,
      device: dto.device,
      notes: dto.notes,
      measurements,
      corrections: diffCorrections(doc.extracted, measurements),
      confirmedAt: new Date(),
    });
    await doc.save();
    return { ...this.toResponse(doc), profileWeightKg: await this.syncWeight(user._id, doc) };
  }

  /** Measurements typed in by the user (no file, no AI). */
  async createManual(auth: AuthUser, dto: ConfirmReportDto) {
    const user = await this.users.resolve(auth);
    if ((await this.reports.countDocuments({ user: user._id }).exec()) >= MAX_REPORTS) {
      throw new HttpException({ code: 'REPORT_LIMIT', limit: MAX_REPORTS }, HttpStatus.TOO_MANY_REQUESTS);
    }
    const { visitDate, measurements } = this.checked(dto);
    const doc = await this.reports.create({
      user: user._id,
      status: 'confirmed',
      visitDate,
      device: dto.device,
      notes: dto.notes,
      measurements,
      confirmedAt: new Date(),
    });
    return { ...this.toResponse(doc), profileWeightKg: await this.syncWeight(user._id, doc) };
  }

  async fileUrl(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (!doc.source) throw new NotFoundException({ code: 'NO_FILE' });
    const expiresIn = 300;
    return { url: await this.storage.signedUrl(doc.source.path, expiresIn), expiresIn, mimeType: doc.source.mimeType };
  }

  async remove(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status === 'extracting') throw new ConflictException({ code: 'REPORT_EXTRACTING' });
    await doc.deleteOne();
    if (doc.source) await this.storage.remove(doc.source.path);
  }

  private checked(dto: ConfirmReportDto) {
    const d = new Date(`${dto.visitDate}T00:00:00Z`);
    if (
      Number.isNaN(d.getTime()) ||
      d.toISOString().slice(0, 10) !== dto.visitDate ||
      d.getUTCFullYear() < 2000 ||
      d.getTime() > Date.now() + 86_400_000
    ) {
      throw new BadRequestException({ code: 'INVALID_VISIT_DATE' });
    }
    const measurements = canonicalize(dto.measurements);
    const problem = validateMeasurements(measurements);
    if (problem) throw new BadRequestException({ code: 'INVALID_MEASUREMENT', detail: problem });
    return { visitDate: d, measurements };
  }

  private async runExtraction(id: Types.ObjectId, file: Buffer, mime: UploadMimeType) {
    try {
      const raw = await this.ai.extract(file, mime, {
        system: BODY_SYSTEM_PROMPT,
        instruction: 'Transcribe this body composition report.',
        schema: BodyExtractionSchema,
      });
      if (!raw.isBodyCompositionReport) throw new ExtractionError('NOT_A_REPORT');
      const draft = normalizeBodyExtraction(raw);
      if (draft.measurements.length === 0) throw new ExtractionError('NO_MEASUREMENTS');
      const set = JSON.parse(
        JSON.stringify({
          visitDate: draft.visitDate ? new Date(`${draft.visitDate}T00:00:00Z`) : undefined,
          device: draft.device,
          measurements: draft.measurements,
          extracted: draft.measurements,
          aiWarnings: draft.aiWarnings,
        }),
      ) as object;
      await this.reports.updateOne(
        { _id: id, status: 'extracting' },
        { $set: { ...set, status: 'review', model: DOCUMENT_MODEL }, $unset: { failureCode: 1 } },
      );
    } catch (err) {
      const code = err instanceof ExtractionError ? err.code : 'INTERNAL';
      if (code === 'INTERNAL') this.log.error(`Extraction pipeline error for report ${id.toString()}`);
      await this.reports
        .updateOne({ _id: id, status: 'extracting' }, {
          $set: { status: 'failed', failureCode: code },
          // Nothing was read, so it doesn't use up one of the attempts.
          ...(code === 'AI_BUDGET_REACHED' && { $inc: { attempts: -1 } }),
        })
        .catch(() => this.log.error('Could not record extraction failure'));
    }
  }

  private assertConfigured() {
    if (!this.storage.configured) throw new ServiceUnavailableException({ code: 'STORAGE_NOT_CONFIGURED' });
    if (!this.ai.configured) throw new ServiceUnavailableException({ code: 'AI_NOT_CONFIGURED' });
  }

  private async assertQuota(userId: Types.ObjectId, newUpload: boolean) {
    if ((await this.reports.countDocuments({ user: userId, status: 'extracting' }).exec()) > 0) {
      throw new ConflictException({ code: 'EXTRACTION_IN_PROGRESS' });
    }
    if (!newUpload) return;
    if ((await this.reports.countDocuments({ user: userId }).exec()) >= MAX_REPORTS) {
      throw new HttpException({ code: 'REPORT_LIMIT', limit: MAX_REPORTS }, HttpStatus.TOO_MANY_REQUESTS);
    }
    const since = new Date(Date.now() - 24 * 60 * 60_000);
    if ((await this.reports.countDocuments({ user: userId, createdAt: { $gte: since }, source: { $exists: true } }).exec()) >= DAILY_REPORT_UPLOADS) {
      throw new HttpException({ code: 'UPLOAD_LIMIT', limit: DAILY_REPORT_UPLOADS }, HttpStatus.TOO_MANY_REQUESTS);
    }
  }

  private async owned(userId: Types.ObjectId, id: string): Promise<BodyReportDocument> {
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'REPORT_NOT_FOUND' });
    const doc = await this.reports.findOne({ _id: id, user: userId }).exec();
    if (!doc) throw new NotFoundException({ code: 'REPORT_NOT_FOUND' });
    return doc;
  }

  /**
   * The newest visit's weight becomes the profile weight (used for calorie estimates).
   * Returns the new profile weight, or null when unchanged.
   */
  private async syncWeight(userId: Types.ObjectId, doc: BodyReportDocument): Promise<number | null> {
    const w = doc.measurements.find((m) => m.key === 'weight')?.value;
    if (w == null || !doc.visitDate || w < 30 || w > 300) return null;
    const newer = await this.reports
      .exists({ user: userId, status: 'confirmed', _id: { $ne: doc._id }, visitDate: { $gt: doc.visitDate } })
      .exec();
    if (newer) return null;
    const kg = Math.round(w * 10) / 10;
    const r = await this.profiles.updateOne({ user: userId }, { $set: { weightKg: kg } }).exec();
    return r.matchedCount > 0 ? kg : null;
  }

  private toResponse(doc: BodyReportDocument) {
    const m = (x: { key: string; label?: string; value: number; unit: string; low?: number; high?: number }) => ({
      key: x.key,
      label: x.label ?? null,
      value: x.value,
      unit: x.unit,
      low: x.low ?? null,
      high: x.high ?? null,
    });
    return {
      id: doc._id.toString(),
      status: doc.status,
      visitDate: ymd(doc.visitDate),
      device: doc.device ?? null,
      measurements: doc.measurements.map(m),
      corrections: doc.corrections.map((c) => ({ key: c.key, label: c.label ?? null, from: c.from ?? null, to: c.to ?? null })),
      notes: doc.notes ?? null,
      aiWarnings: doc.aiWarnings,
      source: doc.source ? { mimeType: doc.source.mimeType, size: doc.source.size } : null,
      failureCode: doc.failureCode ?? null,
      canRetry: doc.status === 'failed' && !!doc.source && doc.attempts < MAX_REPORT_ATTEMPTS,
      createdAt: doc.createdAt,
      confirmedAt: doc.confirmedAt ?? null,
      explanation: doc.explanation
        ? {
            lang: doc.explanation.lang,
            previousId: doc.explanation.previousId,
            headline: doc.explanation.headline,
            changes: doc.explanation.changes,
            meaning: doc.explanation.meaning,
            focus: doc.explanation.focus,
          }
        : null,
    };
  }
}
