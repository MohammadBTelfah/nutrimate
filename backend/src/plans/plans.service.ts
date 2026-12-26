import {
  BadRequestException,
  ConflictException,
  HttpException,
  HttpStatus,
  Injectable,
  Logger,
  NotFoundException,
  type OnModuleInit,
  PayloadTooLargeException,
  ServiceUnavailableException,
  UnsupportedMediaTypeException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import type { Env } from '../config/env.validation.js';
import { HealthProfile } from '../profiles/health-profile.schema.js';
import { UsersService } from '../users/users.service.js';
import { assertDay } from '../common/day.js';
import type { ConfirmPlanDto, UpdateCycleDto, UpdateScheduleDto } from './dto/confirm-plan.dto.js';
import { FileStorageService } from '../storage/file-storage.service.js';
import { MAX_IMAGE_BYTES, type UploadMimeType, detectUploadMime, extensionFor } from '../storage/file-signature.js';
import { EXTRACTION_MODEL, ExtractionError, PlanExtractorService } from './plan-extractor.service.js';
import { computeIssues, cycleLength, normalizeExtraction } from './plan-rules.js';
import { NutritionPlan, type NutritionPlanDocument } from './plan.schema.js';

export interface UploadedPlanFile {
  buffer: Buffer;
  size: number;
}

/** Each upload or retry is a paid AI call. */
export const DAILY_UPLOAD_LIMIT = 20; // uploads per user per rolling 24h
export const MAX_ATTEMPTS = 3; // extraction attempts per plan
export const MAX_PLANS = 100; // stored plans per user (history keeps the newest 100)
const STALE_EXTRACTION_MS = 15 * 60_000;

type PlanLean = NutritionPlan & { _id: Types.ObjectId; meals: (NutritionPlan['meals'][number] & { _id: Types.ObjectId })[] };

@Injectable()
export class PlansService implements OnModuleInit {
  private readonly log = new Logger(PlansService.name);
  private readonly maxBytes: number;

  constructor(
    @InjectModel(NutritionPlan.name) private readonly plans: Model<NutritionPlan>,
    @InjectModel(HealthProfile.name) private readonly profiles: Model<HealthProfile>,
    private readonly users: UsersService,
    private readonly storage: FileStorageService,
    private readonly extractor: PlanExtractorService,
    config: ConfigService<Env, true>,
  ) {
    this.maxBytes = config.get('PLAN_MAX_UPLOAD_MB', { infer: true }) * 1024 * 1024;
  }

  /** Extractions run in-process; any left running by a restart are marked failed (retryable). */
  async onModuleInit() {
    try {
      await this.plans.updateMany(
        { status: 'extracting', updatedAt: { $lt: new Date(Date.now() - STALE_EXTRACTION_MS) } },
        { $set: { status: 'failed', failureCode: 'INTERRUPTED' } },
      );
    } catch {
      this.log.warn('Could not sweep stale extractions');
    }
  }

  async list(auth: AuthUser) {
    const user = await this.users.resolve(auth);
    // Only what the list shows: meal days (for count and cycle length), not the meals themselves.
    const docs = await this.plans
      .find({ user: user._id })
      .select('title status isActive meals.day dailyTotals failureCode createdAt confirmedAt endedAt')
      .sort({ createdAt: -1 })
      .limit(100)
      .lean<PlanLean[]>()
      .exec();
    return docs.map((d) => ({
      id: d._id.toString(),
      title: d.title ?? null,
      status: d.status,
      isActive: d.isActive,
      mealCount: d.meals.length,
      cycleDays: cycleLength(d.meals),
      dailyTotals: d.dailyTotals ?? null,
      failureCode: d.failureCode ?? null,
      createdAt: d.createdAt,
      confirmedAt: d.confirmedAt ?? null,
      endedAt: d.endedAt ?? null,
    }));
  }

  async get(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    return this.toResponse(await this.owned(user._id, id));
  }

  async active(auth: AuthUser) {
    const user = await this.users.resolve(auth);
    const doc = await this.plans.findOne({ user: user._id, isActive: true }).exec();
    if (!doc) throw new NotFoundException({ code: 'NO_ACTIVE_PLAN' });
    return this.toResponse(doc);
  }

  async upload(auth: AuthUser, file: UploadedPlanFile | undefined) {
    if (!file?.buffer?.length) throw new BadRequestException({ code: 'FILE_REQUIRED' });
    this.assertConfigured();
    const mime = detectUploadMime(file.buffer);
    if (!mime) throw new UnsupportedMediaTypeException({ code: 'UNSUPPORTED_FILE' });
    const limit = mime === 'application/pdf' ? this.maxBytes : Math.min(this.maxBytes, MAX_IMAGE_BYTES);
    if (file.size > limit) throw new PayloadTooLargeException({ code: 'FILE_TOO_LARGE', maxBytes: limit });

    const user = await this.users.resolve(auth);
    await this.assertQuota(user._id);

    const id = new Types.ObjectId();
    // Path holds only opaque ids: no names, emails or original file names.
    const path = `plans/${user._id.toString()}/${id.toString()}.${extensionFor(mime)}`;
    await this.storage.upload(path, file.buffer, mime);
    const doc = await this.plans.create({
      _id: id,
      user: user._id,
      status: 'extracting',
      source: { path, mimeType: mime, size: file.size },
      attempts: 1,
    });
    void this.runExtraction(doc._id, user._id, file.buffer, mime);
    return this.toResponse(doc);
  }

  async retry(auth: AuthUser, id: string) {
    this.assertConfigured();
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status !== 'failed' || !doc.source) throw new ConflictException({ code: 'PLAN_NOT_FAILED' });
    if (doc.attempts >= MAX_ATTEMPTS) throw new HttpException({ code: 'RETRY_LIMIT' }, HttpStatus.TOO_MANY_REQUESTS);
    await this.assertQuota(user._id, false);
    const source = doc.source;
    const file = await this.storage.download(source.path);
    doc.status = 'extracting';
    doc.failureCode = undefined;
    doc.attempts += 1;
    await doc.save();
    void this.runExtraction(doc._id, user._id, file, source.mimeType as UploadMimeType);
    return this.toResponse(doc);
  }

  async confirm(auth: AuthUser, id: string, dto: ConfirmPlanDto) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status !== 'review') throw new ConflictException({ code: 'PLAN_NOT_IN_REVIEW' });
    const allergies = await this.allergiesFor(user._id);
    doc.set({
      title: dto.title,
      meals: dto.meals,
      dailyTotals: dto.dailyTotals,
      notes: dto.notes,
      cycleStart: this.cycleStartOf(dto),
      issues: computeIssues(dto.meals, dto.dailyTotals, allergies),
      status: 'confirmed',
      confirmedAt: new Date(),
    });
    await doc.save();
    if (dto.activate) return this.activate(auth, id, dto.cycleStart);
    return this.toResponse(doc);
  }

  /** A plan the user types in themselves: no file, no AI, saved as confirmed. */
  async createManual(auth: AuthUser, dto: ConfirmPlanDto) {
    const user = await this.users.resolve(auth);
    const count = await this.plans.countDocuments({ user: user._id }).exec();
    if (count >= MAX_PLANS) throw new HttpException({ code: 'PLAN_LIMIT', limit: MAX_PLANS }, HttpStatus.TOO_MANY_REQUESTS);
    const allergies = await this.allergiesFor(user._id);
    const doc = await this.plans.create({
      user: user._id,
      title: dto.title,
      status: 'confirmed',
      meals: dto.meals,
      dailyTotals: dto.dailyTotals,
      notes: dto.notes,
      cycleStart: this.cycleStartOf(dto),
      issues: computeIssues(dto.meals, dto.dailyTotals, allergies),
      confirmedAt: new Date(),
    });
    if (dto.activate) return this.activate(auth, doc._id.toString(), dto.cycleStart);
    return this.toResponse(doc);
  }

  /** Makes this the active plan; the previous active plan is closed (endedAt). */
  async activate(auth: AuthUser, id: string, cycleStart?: string) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status !== 'confirmed') throw new ConflictException({ code: 'PLAN_NOT_CONFIRMED' });
    if (cycleStart !== undefined) {
      doc.cycleStart = assertDay(cycleStart);
      if (doc.isActive) await doc.save();
    }
    if (!doc.isActive) {
      await this.plans.updateMany({ user: user._id, isActive: true }, { $set: { isActive: false, endedAt: new Date() } });
      doc.isActive = true;
      doc.endedAt = null;
      try {
        await doc.save();
      } catch {
        throw new ConflictException({ code: 'ACTIVATION_CONFLICT' });
      }
    }
    return this.toResponse(doc);
  }

  /** Only the user's reminder times change; the dietitian's plan stays as confirmed. */
  async updateSchedule(auth: AuthUser, id: string, dto: UpdateScheduleDto) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status !== 'confirmed') throw new ConflictException({ code: 'PLAN_NOT_CONFIRMED' });
    for (const entry of dto.meals) {
      const meal = doc.meals.find((m) => m._id.toString() === entry.mealId);
      if (!meal) throw new BadRequestException({ code: 'UNKNOWN_MEAL' });
      meal.scheduledTime = entry.time ?? undefined;
    }
    await doc.save();
    return this.toResponse(doc);
  }

  /** Which local date counts as day 1 of a multi-day plan. */
  async updateCycle(auth: AuthUser, id: string, dto: UpdateCycleDto) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.status !== 'confirmed') throw new ConflictException({ code: 'PLAN_NOT_CONFIRMED' });
    doc.cycleStart = assertDay(dto.start);
    await doc.save();
    return this.toResponse(doc);
  }

  private cycleStartOf(dto: ConfirmPlanDto): string | undefined {
    return dto.cycleStart === undefined ? undefined : assertDay(dto.cycleStart);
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
    if (doc.isActive) throw new ConflictException({ code: 'PLAN_ACTIVE' });
    if (doc.status === 'extracting') throw new ConflictException({ code: 'PLAN_EXTRACTING' });
    await doc.deleteOne();
    if (doc.source) await this.storage.remove(doc.source.path);
  }

  private async runExtraction(planId: Types.ObjectId, userId: Types.ObjectId, file: Buffer, mime: UploadMimeType) {
    try {
      const draft = normalizeExtraction(await this.extractor.extract(file, mime));
      const issues = computeIssues(draft.meals, draft.dailyTotals, await this.allergiesFor(userId));
      // JSON round-trip drops undefined fields.
      const set = JSON.parse(JSON.stringify({ ...draft, issues })) as object;
      await this.plans.updateOne(
        { _id: planId, status: 'extracting' },
        { $set: { ...set, status: 'review', model: EXTRACTION_MODEL }, $unset: { failureCode: 1 } },
      );
    } catch (err) {
      const code = err instanceof ExtractionError ? err.code : 'INTERNAL';
      if (code === 'INTERNAL') this.log.error(`Extraction pipeline error for plan ${planId.toString()}`);
      await this.plans
        .updateOne({ _id: planId, status: 'extracting' }, {
          $set: { status: 'failed', failureCode: code },
          // Nothing was read, so it doesn't use up one of the attempts.
          ...(code === 'AI_BUDGET_REACHED' && { $inc: { attempts: -1 } }),
        })
        .catch(() => this.log.error('Could not record extraction failure'));
    }
  }

  private assertConfigured() {
    if (!this.storage.configured) throw new ServiceUnavailableException({ code: 'STORAGE_NOT_CONFIGURED' });
    if (!this.extractor.configured) throw new ServiceUnavailableException({ code: 'AI_NOT_CONFIGURED' });
  }

  private async assertQuota(userId: Types.ObjectId, newUpload = true) {
    const since = new Date(Date.now() - 24 * 60 * 60_000);
    const count = await this.plans.countDocuments({ user: userId, createdAt: { $gte: since } }).exec();
    const pending = await this.plans.countDocuments({ user: userId, status: 'extracting' }).exec();
    if (pending > 0) throw new ConflictException({ code: 'EXTRACTION_IN_PROGRESS' });
    if (newUpload && (await this.plans.countDocuments({ user: userId }).exec()) >= MAX_PLANS) {
      throw new HttpException({ code: 'PLAN_LIMIT', limit: MAX_PLANS }, HttpStatus.TOO_MANY_REQUESTS);
    }
    if (newUpload && count >= DAILY_UPLOAD_LIMIT) {
      throw new HttpException({ code: 'UPLOAD_LIMIT', limit: DAILY_UPLOAD_LIMIT }, HttpStatus.TOO_MANY_REQUESTS);
    }
  }

  private async allergiesFor(userId: Types.ObjectId): Promise<string[]> {
    const p = await this.profiles.findOne({ user: userId }).select('allergies').lean().exec();
    return p?.allergies ?? [];
  }

  private async owned(userId: Types.ObjectId, id: string): Promise<NutritionPlanDocument> {
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'PLAN_NOT_FOUND' });
    const doc = await this.plans.findOne({ _id: id, user: userId }).exec();
    if (!doc) throw new NotFoundException({ code: 'PLAN_NOT_FOUND' });
    return doc;
  }

  private toResponse(doc: NutritionPlanDocument) {
    return {
      id: doc._id.toString(),
      title: doc.title ?? null,
      status: doc.status,
      isActive: doc.isActive,
      source: doc.source ? { mimeType: doc.source.mimeType, size: doc.source.size } : null,
      meals: doc.meals.map((m) => ({
        id: m._id.toString(),
        name: m.name,
        day: m.day ?? null,
        time: m.time ?? null,
        scheduledTime: m.scheduledTime ?? null,
        items: m.items.map((i) => ({ name: i.name, quantity: i.quantity ?? null, unit: i.unit ?? null, notes: i.notes ?? null })),
        instructions: m.instructions ?? null,
        calories: m.calories ?? null,
        proteinG: m.proteinG ?? null,
        carbsG: m.carbsG ?? null,
        fatG: m.fatG ?? null,
        estimate: m.estimate?.calories != null
          ? { calories: m.estimate.calories, proteinG: m.estimate.proteinG ?? null, carbsG: m.estimate.carbsG ?? null, fatG: m.estimate.fatG ?? null }
          : null,
      })),
      estimatedAt: doc.estimatedAt ?? null,
      generated: doc.generated ?? false,
      dailyTotals: doc.dailyTotals
        ? {
            calories: doc.dailyTotals.calories ?? null,
            proteinG: doc.dailyTotals.proteinG ?? null,
            carbsG: doc.dailyTotals.carbsG ?? null,
            fatG: doc.dailyTotals.fatG ?? null,
          }
        : null,
      notes: doc.notes ?? null,
      cycleDays: cycleLength(doc.meals),
      // Day 1 defaults to the day the plan was confirmed until the user picks another.
      cycleStart: doc.cycleStart ?? (doc.confirmedAt ?? doc.createdAt)?.toISOString().slice(0, 10) ?? null,
      aiWarnings: doc.aiWarnings,
      issues: doc.issues.map((i) => ({ code: i.code, mealIndex: i.mealIndex ?? null, itemIndex: i.itemIndex ?? null, detail: i.detail ?? null })),
      failureCode: doc.failureCode ?? null,
      canRetry: doc.status === 'failed' && doc.attempts < MAX_ATTEMPTS,
      createdAt: doc.createdAt,
      confirmedAt: doc.confirmedAt ?? null,
      endedAt: doc.endedAt ?? null,
    };
  }
}
