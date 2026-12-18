import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { type HydratedDocument, Types } from 'mongoose';
import { User } from '../users/user.schema.js';

/** Types a user can record by hand, with canonical unit and accepted range. */
export const MEASUREMENT_TYPES = {
  weight: { unit: 'kg', min: 20, max: 400, units: { kg: 1, lb: 0.45359237 } },
  waist: { unit: 'cm', min: 30, max: 250, units: { cm: 1, in: 2.54 } },
  hip: { unit: 'cm', min: 30, max: 250, units: { cm: 1, in: 2.54 } },
  chest: { unit: 'cm', min: 40, max: 250, units: { cm: 1, in: 2.54 } },
  arm: { unit: 'cm', min: 10, max: 100, units: { cm: 1, in: 2.54 } },
  thigh: { unit: 'cm', min: 20, max: 150, units: { cm: 1, in: 2.54 } },
  bodyFatPercent: { unit: '%', min: 1, max: 80, units: { '%': 1 } },
} as const;
export type MeasurementType = keyof typeof MEASUREMENT_TYPES;
export const MEASUREMENT_TYPE_KEYS = Object.keys(MEASUREMENT_TYPES) as MeasurementType[];
export const INPUT_UNITS = ['kg', 'lb', 'cm', 'in', '%'] as const;
export type InputUnit = (typeof INPUT_UNITS)[number];

/** Where the user took the measurement. */
export const MEASUREMENT_SOURCES = ['home', 'clinic', 'gym', 'other'] as const;
export type MeasurementSource = (typeof MEASUREMENT_SOURCES)[number];

@Schema({ timestamps: true, collection: 'healthmeasurements' })
export class HealthMeasurement {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, immutable: true }) user: Types.ObjectId;
  @Prop({ type: String, enum: MEASUREMENT_TYPE_KEYS, required: true }) type: MeasurementType;
  /** Stored in the canonical unit (kg, cm or %). */
  @Prop({ type: Number, required: true, min: 0, max: 1000 }) value: number;
  @Prop({ type: String, required: true }) unit: string;
  /** User's local day, YYYY-MM-DD. */
  @Prop({ type: String, required: true, match: /^\d{4}-\d{2}-\d{2}$/ }) date: string;
  @Prop({ type: String, enum: MEASUREMENT_SOURCES, required: true }) source: MeasurementSource;
  @Prop({ type: String, maxlength: 500 }) note?: string;
  createdAt: Date;
}
export type HealthMeasurementDocument = HydratedDocument<HealthMeasurement>;
export const HealthMeasurementSchema = SchemaFactory.createForClass(HealthMeasurement);
HealthMeasurementSchema.index({ user: 1, type: 1, date: -1 });

/** Convert to the canonical unit; null if the unit doesn't fit the type. */
export function toCanonicalUnit(type: MeasurementType, value: number, unit: InputUnit): number | null {
  const f = (MEASUREMENT_TYPES[type].units as Record<string, number>)[unit];
  return f === undefined ? null : Math.round(value * f * 100) / 100;
}
