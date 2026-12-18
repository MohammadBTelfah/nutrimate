import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsIn,
  IsMongoId,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { cleanText } from '../../common/sanitize.js';
import { SERVING_UNITS, type ServingUnit } from '../food.schema.js';

export const clean = (max: number) =>
  Transform(({ value }) => (typeof value === 'string' ? cleanText(value, max) : value));
const num = (max: number) => [IsOptional(), IsNumber({ maxDecimalPlaces: 2 }), Min(0), Max(max)];
const apply = (ds: PropertyDecorator[]): PropertyDecorator => (t, k) => ds.forEach((d) => d(t, k));
export const Nutr = (max: number) => apply(num(max));

export class CreateFoodDto {
  @clean(120) @IsString() @MinLength(1) @MaxLength(120) name: string;
  @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) @Max(5000) servingAmount: number;
  @IsIn(SERVING_UNITS) servingUnit: ServingUnit;
  @Nutr(10_000) calories?: number;
  @Nutr(1_000) proteinG?: number;
  @Nutr(2_000) carbsG?: number;
  @Nutr(1_000) fatG?: number;
  /** e.g. "package label". Defaults to "Entered by you". */
  @clean(200) @IsOptional() @IsString() @MaxLength(200) source?: string;
}

export class FoodItemDto {
  @IsOptional() @IsMongoId() foodId?: string;
  @clean(120) @IsString() @MinLength(1) @MaxLength(120) name: string;
  /** Amount in the food's serving unit (required with foodId). */
  @IsOptional() @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) @Max(5000) amount?: number;
  @clean(20) @IsOptional() @IsString() @MaxLength(20) unit?: string;
  @Nutr(10_000) calories?: number;
  @Nutr(1_000) proteinG?: number;
  @Nutr(2_000) carbsG?: number;
  @Nutr(1_000) fatG?: number;
  /** For items without foodId: "estimate" when the values came from a reviewed AI photo estimate. */
  @IsOptional() @IsIn(['user', 'estimate']) basis?: 'user' | 'estimate';
}

export class SavedMealDto {
  @clean(120) @IsString() @MinLength(1) @MaxLength(120) name: string;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(40)
  @ValidateNested({ each: true })
  @Type(() => FoodItemDto)
  items: FoodItemDto[];
}
