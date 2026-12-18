import { HttpException, HttpStatus, Injectable } from '@nestjs/common';
import { InjectModel, Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import { User } from '../users/user.schema.js';

/** Paid AI calls per user per UTC day. */
export const AI_DAILY_LIMITS = { mealPhoto: 20, chat: 60, insights: 5, bodyExplain: 10, planEstimate: 10, foodSwap: 20, planGenerate: 3 } as const;
export type AiKind = keyof typeof AI_DAILY_LIMITS;

/** Counts only: no prompts, answers or health data are stored. */
@Schema({ collection: 'aiusage' })
export class AiUsage {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true }) user: Types.ObjectId;
  @Prop({ type: String, required: true }) kind: string;
  @Prop({ type: String, required: true }) day: string;
  @Prop({ type: Number, required: true, default: 0 }) count: number;
}
export const AiUsageSchema = SchemaFactory.createForClass(AiUsage);
AiUsageSchema.index({ user: 1, kind: 1, day: 1 }, { unique: true });

@Injectable()
export class AiQuotaService {
  constructor(@InjectModel(AiUsage.name) private readonly usage: Model<AiUsage>) {}

  /** Takes one call from today's allowance, or throws 429 AI_DAILY_LIMIT. */
  async take(userId: Types.ObjectId, kind: AiKind, now = new Date()) {
    const limit = AI_DAILY_LIMITS[kind];
    const day = now.toISOString().slice(0, 10);
    try {
      // Matches only while under the limit; at the limit the upsert hits the unique index.
      await this.usage.updateOne({ user: userId, kind, day, count: { $lt: limit } }, { $inc: { count: 1 } }, { upsert: true }).exec();
    } catch (err) {
      if ((err as { code?: number }).code === 11000) {
        throw new HttpException({ code: 'AI_DAILY_LIMIT', limit }, HttpStatus.TOO_MANY_REQUESTS);
      }
      throw err;
    }
    return { day, release: () => this.usage.updateOne({ user: userId, kind, day, count: { $gt: 0 } }, { $inc: { count: -1 } }).exec() };
  }
}
