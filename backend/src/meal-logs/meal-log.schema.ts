import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { type HydratedDocument, Types } from 'mongoose';
import { HHMM } from '../common/sanitize.js';
import { BASES, type Basis } from '../nutrition/nutrition.js';
import { User } from '../users/user.schema.js';

/** eaten = confirmed by the user; skipped; later = ate, will record details later. */
export const LOG_STATUSES = ['eaten', 'skipped', 'later'] as const;
export type LogStatus = (typeof LOG_STATUSES)[number];

const nut = (max: number) => ({ type: Number, min: 0, max, default: null });

@Schema({ _id: false })
export class LoggedItem {
  @Prop({ type: Types.ObjectId, ref: 'Food' }) foodId?: Types.ObjectId;
  @Prop({ type: String, required: true, maxlength: 120 }) name: string;
  @Prop({ type: Number, min: 0, max: 5000 }) amount?: number;
  @Prop({ type: String, maxlength: 20 }) unit?: string;
  @Prop(nut(10_000)) calories: number | null;
  @Prop(nut(1_000)) proteinG: number | null;
  @Prop(nut(2_000)) carbsG: number | null;
  @Prop(nut(1_000)) fatG: number | null;
  @Prop({ type: String, enum: BASES, required: true }) basis: Basis;
}
const LoggedItemSchema = SchemaFactory.createForClass(LoggedItem);

/**
 * What the user actually did for one meal on one day. Separate from the plan:
 * a planned meal counts only once the user records it here.
 */
@Schema({ timestamps: true })
export class MealLog {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, immutable: true }) user: Types.ObjectId;
  /** The user's local calendar day, YYYY-MM-DD. */
  @Prop({ type: String, required: true, match: /^\d{4}-\d{2}-\d{2}$/, immutable: true }) date: string;
  @Prop({ type: String, enum: LOG_STATUSES, required: true }) status: LogStatus;
  /** Planned meal this records (absent for extra meals). */
  @Prop({ type: Types.ObjectId, immutable: true }) planMealId?: Types.ObjectId;
  @Prop({ type: Types.ObjectId, immutable: true }) planId?: Types.ObjectId;
  @Prop({ type: String, required: true, maxlength: 120 }) name: string;
  @Prop({ type: String, match: HHMM }) time?: string;
  @Prop({ type: [LoggedItemSchema], default: [] }) items: LoggedItem[];
  @Prop({ type: String, maxlength: 1000 }) notes?: string;
  /** Alternatives picked for plan items such as "tea or coffee"; values stay the plan's. */
  @Prop({ type: [{ type: String, maxlength: 120 }], default: undefined }) choices?: string[];
}

export type MealLogDocument = HydratedDocument<MealLog>;
export const MealLogSchema = SchemaFactory.createForClass(MealLog);
MealLogSchema.index({ user: 1, date: 1 });
// One record per planned meal per day.
MealLogSchema.index(
  { user: 1, date: 1, planMealId: 1 },
  { unique: true, partialFilterExpression: { planMealId: { $exists: true } } },
);
