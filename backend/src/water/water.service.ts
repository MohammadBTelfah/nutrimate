import { BadRequestException, HttpException, HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { addDays, assertDay } from '../common/day.js';
import { HealthProfile } from '../profiles/health-profile.schema.js';
import { UsersService } from '../users/users.service.js';
import type { AddWaterDto } from './dto/water.dto.js';
import { UserPreferences, WaterLog } from './water.schema.js';

export const MAX_WATER_ENTRIES_PER_DAY = 100;
export const MAX_HISTORY_DAYS = 366;

/** Suggested daily water when the user set none: ~35 ml per kg of body weight, rounded to 50 ml (1.5–4.5 L). */
export function autoWaterGoal(weightKg: number | null | undefined): number | null {
  if (weightKg == null || !(weightKg > 0)) return null;
  return Math.min(4500, Math.max(1500, Math.round((weightKg * 35) / 50) * 50));
}

@Injectable()
export class WaterService {
  constructor(
    @InjectModel(WaterLog.name) private readonly water: Model<WaterLog>,
    @InjectModel(UserPreferences.name) private readonly prefs: Model<UserPreferences>,
    private readonly users: UsersService,
    @InjectModel(HealthProfile.name) private readonly profiles: Model<HealthProfile>,
  ) {}

  async day(auth: AuthUser, date: unknown) {
    const day = assertDay(date);
    const user = await this.users.resolve(auth);
    return this.dayFor(user._id, day);
  }

  async add(auth: AuthUser, dto: AddWaterDto) {
    const day = assertDay(dto.date);
    const user = await this.users.resolve(auth);
    if ((await this.water.countDocuments({ user: user._id, date: day }).exec()) >= MAX_WATER_ENTRIES_PER_DAY) {
      throw new HttpException({ code: 'WATER_LIMIT' }, HttpStatus.TOO_MANY_REQUESTS);
    }
    await this.water.create({ user: user._id, date: day, ml: dto.ml });
    return this.dayFor(user._id, day);
  }

  async remove(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'WATER_NOT_FOUND' });
    const doc = await this.water.findOneAndDelete({ _id: id, user: user._id }).exec();
    if (!doc) throw new NotFoundException({ code: 'WATER_NOT_FOUND' });
    return this.dayFor(user._id, doc.date);
  }

  async setGoal(auth: AuthUser, goalMl: number | null) {
    const user = await this.users.resolve(auth);
    await this.prefs
      .updateOne({ user: user._id }, { $set: { waterGoalMl: goalMl } }, { upsert: true, runValidators: true })
      .exec();
    return this.goalInfo(user._id);
  }

  /** Daily totals for every day in [from, to] (days without entries = 0). */
  async history(auth: AuthUser, from: unknown, to: unknown) {
    const start = assertDay(from);
    const end = assertDay(to);
    if (end < start) throw new BadRequestException({ code: 'INVALID_RANGE' });
    const days: string[] = [];
    for (let d = start; d <= end; d = addDays(d, 1)) {
      days.push(d);
      if (days.length > MAX_HISTORY_DAYS) throw new BadRequestException({ code: 'INVALID_RANGE' });
    }
    const user = await this.users.resolve(auth);
    const rows = await this.water
      .aggregate<{ _id: string; total: number }>([
        { $match: { user: user._id, date: { $gte: start, $lte: end } } },
        { $group: { _id: '$date', total: { $sum: '$ml' } } },
      ])
      .exec();
    const byDay = new Map(rows.map((r) => [r._id, r.total]));
    return { ...(await this.goalInfo(user._id)), days: days.map((d) => ({ date: d, totalMl: byDay.get(d) ?? 0 })) };
  }

  async goal(userId: Types.ObjectId): Promise<number | null> {
    return (await this.goalInfo(userId)).goalMl;
  }

  /** The user's own goal, else one suggested from their profile weight (follows weight changes). */
  async goalInfo(userId: Types.ObjectId): Promise<{ goalMl: number | null; goalSource: 'user' | 'auto' | null }> {
    const p = await this.prefs.findOne({ user: userId }).lean().exec();
    if (p?.waterGoalMl != null) return { goalMl: p.waterGoalMl, goalSource: 'user' };
    const profile = await this.profiles.findOne({ user: userId }).select('weightKg').lean().exec();
    const auto = autoWaterGoal(profile?.weightKg);
    return { goalMl: auto, goalSource: auto == null ? null : 'auto' };
  }

  async dayFor(userId: Types.ObjectId, day: string) {
    const entries = await this.water.find({ user: userId, date: day }).sort({ createdAt: 1 }).lean().exec();
    return {
      date: day,
      totalMl: entries.reduce((s, e) => s + e.ml, 0),
      ...(await this.goalInfo(userId)),
      entries: entries.map((e) => ({ id: e._id.toString(), ml: e.ml, at: e.createdAt })),
    };
  }
}
