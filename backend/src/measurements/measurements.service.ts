import { BadRequestException, HttpException, HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { BodyReport } from '../body-reports/body-report.schema.js';
import { assertDay } from '../common/day.js';
import { HealthProfile } from '../profiles/health-profile.schema.js';
import { UsersService } from '../users/users.service.js';
import type { CreateMeasurementDto } from './dto/measurement.dto.js';
import {
  HealthMeasurement,
  type HealthMeasurementDocument,
  MEASUREMENT_TYPES,
  type MeasurementType,
  toCanonicalUnit,
} from './measurement.schema.js';
import { mergeSeries, weightProgress } from './progress.js';

export const MAX_PER_DAY = 50;
export const MAX_TOTAL = 10_000;

/** Metrics that can be charted, with where they can come from. */
export const SERIES = {
  weight: { manual: 'weight', report: 'weight', unit: 'kg' },
  bodyFatPercent: { manual: 'bodyFatPercent', report: 'bodyFatPercent', unit: '%' },
  bodyFatMass: { manual: null, report: 'bodyFatMass', unit: 'kg' },
  skeletalMuscleMass: { manual: null, report: 'skeletalMuscleMass', unit: 'kg' },
  waist: { manual: 'waist', report: 'waist', unit: 'cm' },
  hip: { manual: 'hip', report: 'hip', unit: 'cm' },
  chest: { manual: 'chest', report: null, unit: 'cm' },
  arm: { manual: 'arm', report: null, unit: 'cm' },
  thigh: { manual: 'thigh', report: null, unit: 'cm' },
} as const;
export type SeriesKey = keyof typeof SERIES;

@Injectable()
export class MeasurementsService {
  constructor(
    @InjectModel(HealthMeasurement.name) private readonly entries: Model<HealthMeasurement>,
    @InjectModel(BodyReport.name) private readonly reports: Model<BodyReport>,
    @InjectModel(HealthProfile.name) private readonly profiles: Model<HealthProfile>,
    private readonly users: UsersService,
  ) {}

  async create(auth: AuthUser, dto: CreateMeasurementDto) {
    const day = assertDay(dto.date);
    const spec = MEASUREMENT_TYPES[dto.type];
    const value = toCanonicalUnit(dto.type, dto.value, dto.unit);
    if (value === null) throw new BadRequestException({ code: 'UNIT_MISMATCH' });
    if (value < spec.min || value > spec.max) throw new BadRequestException({ code: 'OUT_OF_RANGE', min: spec.min, max: spec.max, unit: spec.unit });
    const user = await this.users.resolve(auth);
    if ((await this.entries.countDocuments({ user: user._id, date: day }).exec()) >= MAX_PER_DAY) {
      throw new HttpException({ code: 'MEASUREMENT_LIMIT' }, HttpStatus.TOO_MANY_REQUESTS);
    }
    if ((await this.entries.countDocuments({ user: user._id }).exec()) >= MAX_TOTAL) {
      throw new HttpException({ code: 'MEASUREMENT_LIMIT' }, HttpStatus.TOO_MANY_REQUESTS);
    }
    const doc = await this.entries.create({
      user: user._id,
      type: dto.type,
      value,
      unit: spec.unit,
      date: day,
      source: dto.source,
      note: dto.note,
    });
    return this.toResponse(doc);
  }

  async remove(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'MEASUREMENT_NOT_FOUND' });
    const res = await this.entries.deleteOne({ _id: id, user: user._id }).exec();
    if (res.deletedCount === 0) throw new NotFoundException({ code: 'MEASUREMENT_NOT_FOUND' });
  }

  /**
   * One metric over time from the user's own entries and confirmed body reports
   * (each point keeps its source). `from` omitted = all time.
   */
  async series(auth: AuthUser, metric: unknown, from: unknown) {
    if (typeof metric !== 'string' || !Object.hasOwn(SERIES, metric)) throw new BadRequestException({ code: 'INVALID_METRIC' });
    const key = metric as SeriesKey;
    const start = from === undefined || from === '' ? null : assertDay(from);
    const spec = SERIES[key];
    const user = await this.users.resolve(auth);

    const [manual, reports, profile] = await Promise.all([
      spec.manual
        ? this.entries
            .find({ user: user._id, type: spec.manual as MeasurementType, ...(start ? { date: { $gte: start } } : {}) })
            .sort({ date: 1, createdAt: 1 })
            .limit(MAX_TOTAL)
            .exec()
        : Promise.resolve([] as HealthMeasurementDocument[]),
      spec.report
        ? this.reports
            .find({
              user: user._id,
              status: 'confirmed',
              'measurements.key': spec.report,
              ...(start ? { visitDate: { $gte: new Date(`${start}T00:00:00Z`) } } : {}),
            })
            .sort({ visitDate: 1 })
            .limit(1000)
            .lean()
            .exec()
        : Promise.resolve([]),
      key === 'weight' ? this.profiles.findOne({ user: user._id }).lean().exec() : Promise.resolve(null),
    ]);

    const points = mergeSeries([
      ...manual.map((m) => ({ date: m.date, value: m.value, source: m.source as string, id: m._id.toString(), note: m.note ?? null })),
      ...reports
        .filter((r) => r.visitDate)
        .map((r) => ({
          date: r.visitDate!.toISOString().slice(0, 10),
          value: r.measurements.find((m) => m.key === spec.report)!.value,
          source: 'body-report',
          id: r._id.toString(),
          note: null,
        })),
    ]);

    return {
      metric: key,
      unit: spec.unit,
      points,
      target: key === 'weight' ? (profile?.targetWeightKg ?? null) : null,
      progress: key === 'weight' ? weightProgress(points, profile?.targetWeightKg ?? null) : null,
    };
  }

  private toResponse(d: HealthMeasurementDocument) {
    return { id: d._id.toString(), type: d.type, value: d.value, unit: d.unit, date: d.date, source: d.source, note: d.note ?? null };
  }
}
