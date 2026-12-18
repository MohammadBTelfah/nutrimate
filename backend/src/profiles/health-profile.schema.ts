import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { type HydratedDocument, Types } from 'mongoose';
import { ACTIVITY_LEVELS, GENDERS, GOALS, type ActivityLevel, type Gender, type Goal } from './health-calculations.js';

const tagList = {
  type: [{ type: String, trim: true, maxlength: 60 }],
  default: [],
  validate: { validator: (v: string[]) => v.length <= 30, message: 'too many items' },
};

@Schema({ timestamps: true, collection: 'healthprofiles' })
export class HealthProfile {
  @Prop({ type: Types.ObjectId, ref: 'User', required: true, unique: true, index: true, immutable: true })
  user: Types.ObjectId;

  @Prop({ required: true, trim: true, minlength: 1, maxlength: 100 })
  fullName: string;

  @Prop({ required: true })
  dateOfBirth: Date;

  @Prop({ type: String, required: true, enum: GENDERS })
  gender: Gender;

  @Prop({ required: true, min: 100, max: 250 })
  heightCm: number;

  @Prop({ required: true, min: 30, max: 300 })
  weightKg: number;

  @Prop({ required: true, min: 30, max: 300 })
  targetWeightKg: number;

  @Prop({ type: String, required: true, enum: ACTIVITY_LEVELS })
  activityLevel: ActivityLevel;

  @Prop({ type: String, required: true, enum: GOALS })
  goal: Goal;

  @Prop(tagList) dietaryPreferences: string[];
  @Prop(tagList) allergies: string[];
  @Prop(tagList) intolerances: string[];
  @Prop(tagList) medicalConditions: string[];

  @Prop({ required: true, match: /^([01]\d|2[0-3]):[0-5]\d$/ })
  sleepTime: string;

  @Prop({ required: true, match: /^([01]\d|2[0-3]):[0-5]\d$/ })
  wakeTime: string;
}

export type HealthProfileDocument = HydratedDocument<HealthProfile>;
export const HealthProfileSchema = SchemaFactory.createForClass(HealthProfile);

