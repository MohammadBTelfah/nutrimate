import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';

/** Reference to a file in the private bucket. The path is never sent to clients. */
@Schema({ _id: false })
export class StoredFile {
  @Prop({ type: String, required: true }) path: string;
  @Prop({ type: String, required: true }) mimeType: string;
  @Prop({ type: Number, required: true }) size: number;
}
export const StoredFileSchema = SchemaFactory.createForClass(StoredFile);
