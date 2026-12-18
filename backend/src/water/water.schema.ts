import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Types } from 'mongoose';
import { User } from '../users/user.schema.js';

@Schema({ timestamps: { createdAt: true, updatedAt: false } })
export class WaterLog {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, immutable: true }) user: Types.ObjectId;
  @Prop({ type: String, required: true, match: /^\d{4}-\d{2}-\d{2}$/, immutable: true }) date: string;
  @Prop({ type: Number, required: true, min: 1, max: 5000 }) ml: number;
  createdAt: Date;
}
export const WaterLogSchema = SchemaFactory.createForClass(WaterLog);
WaterLogSchema.index({ user: 1, date: 1 });

/** Per-user settings that don't belong to the health profile. */
@Schema({ timestamps: true, collection: 'userpreferences' })
export class UserPreferences {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, unique: true, immutable: true }) user: Types.ObjectId;
  /** The user's own daily water goal; null = none set (a goal suggested from their weight is used). */
  @Prop({ type: Number, min: 250, max: 10_000, default: null }) waterGoalMl: number | null;
}
export const UserPreferencesSchema = SchemaFactory.createForClass(UserPreferences);
