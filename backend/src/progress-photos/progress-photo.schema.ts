import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Types } from 'mongoose';
import { StoredFile, StoredFileSchema } from '../storage/stored-file.schema.js';
import { User } from '../users/user.schema.js';

/** A private progress photo; the file lives in the private bucket and is only reached through short signed links. */
@Schema({ timestamps: { createdAt: true, updatedAt: false } })
export class ProgressPhoto {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, immutable: true }) user: Types.ObjectId;
  /** The user's local day the photo is for, YYYY-MM-DD. */
  @Prop({ type: String, required: true, match: /^\d{4}-\d{2}-\d{2}$/, immutable: true }) date: string;
  @Prop({ type: StoredFileSchema, required: true, immutable: true }) file: StoredFile;
  createdAt: Date;
}
export const ProgressPhotoSchema = SchemaFactory.createForClass(ProgressPhoto);
ProgressPhotoSchema.index({ user: 1, date: -1 });
