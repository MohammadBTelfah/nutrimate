import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { type HydratedDocument, Types } from 'mongoose';
import { User } from '../users/user.schema.js';
import { StoredFile, StoredFileSchema } from '../storage/stored-file.schema.js';

export const REPORT_STATUSES = ['extracting', 'review', 'confirmed', 'failed'] as const;
export type ReportStatus = (typeof REPORT_STATUSES)[number];

@Schema({ _id: false })
export class Measurement {
  @Prop({ type: String, required: true, maxlength: 40 }) key: string;
  @Prop({ type: String, maxlength: 60 }) label?: string;
  /** Signed only for "control" metrics; per-metric ranges are enforced in metrics.ts. */
  @Prop({ type: Number, required: true, min: -100_000, max: 100_000 }) value: number;
  @Prop({ type: String, maxlength: 20, default: '' }) unit: string;
  /** Normal range as printed on the report. */
  @Prop({ type: Number, min: -100_000, max: 100_000 }) low?: number;
  @Prop({ type: Number, min: -100_000, max: 100_000 }) high?: number;
}
const MeasurementSchema = SchemaFactory.createForClass(Measurement);

@Schema({ _id: false })
export class Correction {
  @Prop({ type: String, required: true }) key: string;
  @Prop({ type: String }) label?: string;
  @Prop({ type: Number }) from?: number;
  @Prop({ type: Number }) to?: number;
}
const CorrectionSchema = SchemaFactory.createForClass(Correction);

export interface ReportExplanation {
  lang: string;
  /** Previous confirmed visit it was compared with, or null for the first visit. */
  previousId: string | null;
  headline: string;
  changes: string[];
  meaning: string[];
  focus: string[];
  createdAt: Date;
}

@Schema({ timestamps: true, collection: 'bodycompositionreports' })
export class BodyReport {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, index: true, immutable: true })
  user: Types.ObjectId;
  @Prop({ type: String, enum: REPORT_STATUSES, required: true }) status: ReportStatus;
  /** Uploaded report; absent for manually entered measurements. */
  @Prop({ type: StoredFileSchema, immutable: true }) source?: StoredFile;
  @Prop({ type: Date }) visitDate?: Date;
  @Prop({ type: String, maxlength: 80 }) device?: string;
  @Prop({ type: [MeasurementSchema], default: [] }) measurements: Measurement[];
  /** The AI reading as first extracted, kept to record user corrections. */
  @Prop({ type: [MeasurementSchema], default: [] }) extracted: Measurement[];
  @Prop({ type: [CorrectionSchema], default: [] }) corrections: Correction[];
  @Prop({ type: String, maxlength: 2000 }) notes?: string;
  @Prop({ type: [String], default: [] }) aiWarnings: string[];
  @Prop({ type: String }) failureCode?: string;
  @Prop({ type: String }) model?: string;
  @Prop({ type: Number, default: 0 }) attempts: number;
  @Prop({ type: Date }) confirmedAt?: Date;
  /** AI explanation of this visit (and the change since the previous one), cached per language. */
  @Prop({ type: Object, default: null }) explanation?: ReportExplanation | null;
  createdAt: Date;
  updatedAt: Date;
}

export type BodyReportDocument = HydratedDocument<BodyReport>;
export const BodyReportSchema = SchemaFactory.createForClass(BodyReport);
BodyReportSchema.index({ user: 1, visitDate: -1 });
BodyReportSchema.index({ user: 1, createdAt: -1 });
