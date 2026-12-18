import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { type HydratedDocument, Types } from 'mongoose';
import { User } from '../users/user.schema.js';

export const PLAN_STATUSES = ['extracting', 'review', 'confirmed', 'failed'] as const;
export type PlanStatus = (typeof PLAN_STATUSES)[number];

const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;
const optNum = (max: number) => ({ type: Number, min: 0, max });

@Schema({ _id: false })
export class PlanItem {
  @Prop({ type: String, required: true, maxlength: 200 }) name: string;
  @Prop(optNum(100_000)) quantity?: number;
  @Prop({ type: String, maxlength: 40 }) unit?: string;
  @Prop({ type: String, maxlength: 500 }) notes?: string;
}
const PlanItemSchema = SchemaFactory.createForClass(PlanItem);

@Schema({ _id: false })
export class MacroTotals {
  @Prop(optNum(20_000)) calories?: number;
  @Prop(optNum(2_000)) proteinG?: number;
  @Prop(optNum(4_000)) carbsG?: number;
  @Prop(optNum(2_000)) fatG?: number;
}
const MacroTotalsSchema = SchemaFactory.createForClass(MacroTotals);

@Schema()
export class PlanMeal {
  _id: Types.ObjectId;
  @Prop({ type: String, required: true, maxlength: 120 }) name: string;
  /** Day of a multi-day plan (1–7). Absent = the meal is the same every day. */
  @Prop({ type: Number, min: 1, max: 7 }) day?: number;
  /** Time as written by the dietitian. Never changed after confirmation. */
  @Prop({ type: String, match: HHMM }) time?: string;
  /** User's own reminder time for the daily schedule (overrides `time`). */
  @Prop({ type: String, match: HHMM }) scheduledTime?: string;
  @Prop({ type: [PlanItemSchema], default: [] }) items: PlanItem[];
  @Prop({ type: String, maxlength: 1000 }) instructions?: string;
  @Prop(optNum(10_000)) calories?: number;
  @Prop(optNum(1_000)) proteinG?: number;
  @Prop(optNum(2_000)) carbsG?: number;
  @Prop(optNum(1_000)) fatG?: number;
  /** AI estimate from the listed foods; never mixed with the dietitian's written values. */
  @Prop({ type: MacroTotalsSchema }) estimate?: MacroTotals;
}
const PlanMealSchema = SchemaFactory.createForClass(PlanMeal);

@Schema({ _id: false })
export class PlanIssue {
  @Prop({ type: String, required: true }) code: string;
  @Prop({ type: Number }) mealIndex?: number;
  @Prop({ type: Number }) itemIndex?: number;
  /** Short non-sensitive detail, e.g. computed vs stated kcal or the matched allergen. */
  @Prop({ type: String, maxlength: 200 }) detail?: string;
}
const PlanIssueSchema = SchemaFactory.createForClass(PlanIssue);

@Schema({ _id: false })
export class PlanSource {
  @Prop({ type: String, required: true }) path: string;
  @Prop({ type: String, required: true }) mimeType: string;
  @Prop({ type: Number, required: true }) size: number;
}
const PlanSourceSchema = SchemaFactory.createForClass(PlanSource);

@Schema({ timestamps: true, collection: 'nutritionplans' })
export class NutritionPlan {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, index: true, immutable: true })
  user: Types.ObjectId;
  @Prop({ type: String, maxlength: 120 }) title?: string;
  @Prop({ type: String, enum: PLAN_STATUSES, required: true }) status: PlanStatus;
  @Prop({ type: Boolean, default: false }) isActive: boolean;
  /** Uploaded file; absent for plans the user typed in manually. */
  @Prop({ type: PlanSourceSchema, immutable: true }) source?: PlanSource;
  @Prop({ type: [PlanMealSchema], default: [] }) meals: PlanMeal[];
  /** Local date the user counts as day 1 of a multi-day plan ("YYYY-MM-DD"). */
  @Prop({ type: String, match: /^\d{4}-\d{2}-\d{2}$/ }) cycleStart?: string;
  @Prop({ type: MacroTotalsSchema }) dailyTotals?: MacroTotals;
  @Prop({ type: String, maxlength: 2000 }) notes?: string;
  /** Things the AI could not read or skipped. Shown during review. */
  @Prop({ type: [String], default: [] }) aiWarnings: string[];
  /** Deterministic consistency checks. Flags only; the plan is never auto-corrected. */
  @Prop({ type: [PlanIssueSchema], default: [] }) issues: PlanIssue[];
  @Prop({ type: String }) failureCode?: string;
  @Prop({ type: String }) model?: string;
  /** Made by the AI (no dietitian): every meal value is an estimate. */
  @Prop({ type: Boolean, default: false, immutable: true }) generated?: boolean;
  @Prop({ type: Number, default: 0 }) attempts: number;
  @Prop({ type: Date }) confirmedAt?: Date;
  /** When the AI meal estimates were made. */
  @Prop({ type: Date }) estimatedAt?: Date;
  /** When another plan replaced this one as the active plan. */
  @Prop({ type: Date, default: null }) endedAt?: Date | null;
  createdAt: Date;
  updatedAt: Date;
}

export type NutritionPlanDocument = HydratedDocument<NutritionPlan>;
export const NutritionPlanSchema = SchemaFactory.createForClass(NutritionPlan);
NutritionPlanSchema.index({ user: 1, createdAt: -1 });
// At most one active plan per user.
NutritionPlanSchema.index(
  { user: 1, isActive: 1 },
  { unique: true, partialFilterExpression: { isActive: true } },
);
