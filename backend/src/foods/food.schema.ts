import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { type HydratedDocument, Types } from 'mongoose';
import { User } from '../users/user.schema.js';

export const SERVING_UNITS = ['g', 'ml', 'piece', 'tbsp', 'tsp', 'cup', 'slice', 'serving'] as const;
export type ServingUnit = (typeof SERVING_UNITS)[number];

const nut = (max: number) => ({ type: Number, min: 0, max, default: null });

/** A food with values per reference serving. Global (owner null) or a user's custom food. */
@Schema({ timestamps: true })
export class Food {
  /** null = shared database entry; otherwise the user's own custom food. */
  @Prop({ type: Types.ObjectId, ref: User.name, default: null, index: true, immutable: true })
  owner: Types.ObjectId | null;
  /** Stable id for seeded entries (lets the seed update in place). */
  @Prop({ type: String, unique: true, sparse: true }) seedId?: string;
  @Prop({ type: String, required: true, maxlength: 120 }) nameEn: string;
  @Prop({ type: String, required: true, maxlength: 120 }) nameAr: string;
  @Prop({ type: Number, required: true, min: 0.01, max: 5000 }) servingAmount: number;
  @Prop({ type: String, required: true, enum: SERVING_UNITS }) servingUnit: ServingUnit;
  @Prop(nut(10_000)) calories: number | null;
  @Prop(nut(1_000)) proteinG: number | null;
  @Prop(nut(2_000)) carbsG: number | null;
  @Prop(nut(1_000)) fatG: number | null;
  /** Where the numbers come from, shown to the user. */
  @Prop({ type: String, required: true, maxlength: 200 }) source: string;
  /** True only after the values were checked against the cited source. */
  @Prop({ type: Boolean, default: false }) verified: boolean;
  /** Normalized names (Arabic + English) for search. */
  @Prop({ type: String, required: true }) searchText: string;
}

export type FoodDocument = HydratedDocument<Food>;
export const FoodSchema = SchemaFactory.createForClass(Food);
FoodSchema.index({ owner: 1, searchText: 1 });

@Schema({ _id: false })
export class SavedMealItem {
  @Prop({ type: Types.ObjectId, ref: 'Food' }) foodId?: Types.ObjectId;
  @Prop({ type: String, required: true, maxlength: 120 }) name: string;
  @Prop({ type: Number, min: 0, max: 5000 }) amount?: number;
  @Prop({ type: String, maxlength: 20 }) unit?: string;
  @Prop(nut(10_000)) calories: number | null;
  @Prop(nut(1_000)) proteinG: number | null;
  @Prop(nut(2_000)) carbsG: number | null;
  @Prop(nut(1_000)) fatG: number | null;
}
const SavedMealItemSchema = SchemaFactory.createForClass(SavedMealItem);

/** A user's reusable group of foods ("my usual breakfast"). */
@Schema({ timestamps: true })
export class SavedMeal {
  @Prop({ type: Types.ObjectId, ref: User.name, required: true, index: true, immutable: true })
  user: Types.ObjectId;
  @Prop({ type: String, required: true, maxlength: 120 }) name: string;
  @Prop({ type: [SavedMealItemSchema], default: [] }) items: SavedMealItem[];
}
export type SavedMealDocument = HydratedDocument<SavedMeal>;
export const SavedMealSchema = SchemaFactory.createForClass(SavedMeal);
