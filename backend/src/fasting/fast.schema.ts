import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Types } from 'mongoose';
import { User } from '../users/user.schema.js';

/** One fasting period. endedAt null = still fasting (at most one per user). */
@Schema({ timestamps: true, collection: 'fasts' })
export class Fast {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, immutable: true }) user: Types.ObjectId;
  @Prop({ type: Date, required: true }) startedAt: Date;
  /** The user's goal for this fast, in hours. */
  @Prop({ type: Number, required: true, min: 1, max: 72 }) targetHours: number;
  @Prop({ type: Date, default: null }) endedAt: Date | null;
}
export const FastSchema = SchemaFactory.createForClass(Fast);
FastSchema.index({ user: 1, startedAt: -1 });
FastSchema.index({ user: 1 }, { unique: true, partialFilterExpression: { endedAt: null } });
