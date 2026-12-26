import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import type { HydratedDocument } from 'mongoose';

@Schema({ timestamps: true, collection: 'users' })
export class User {
  @Prop({ required: true, unique: true, index: true, immutable: true })
  supabaseId: string;

  @Prop({ trim: true, lowercase: true, maxlength: 254 })
  email?: string;

  /** Set once the account is deleted; only the bare id remains, for a day. */
  @Prop({ type: Date })
  deletedAt?: Date;
}

export type UserDocument = HydratedDocument<User>;
export const UserSchema = SchemaFactory.createForClass(User);
