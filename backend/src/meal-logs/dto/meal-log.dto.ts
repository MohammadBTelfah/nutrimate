import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsMongoId,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { HHMM } from '../../common/sanitize.js';
import { DAY_RE } from '../../common/day.js';
import { FoodItemDto, clean } from '../../foods/dto/food.dto.js';
import { LOG_STATUSES, type LogStatus } from '../meal-log.schema.js';

export class MealLogDto {
  @IsString() @Matches(DAY_RE) date: string;
  @IsIn(LOG_STATUSES) status: LogStatus;
  /** Planned meal of the active plan this records. */
  @IsOptional() @IsMongoId() planMealId?: string;
  /** "Ate it as planned": copy the plan's values for that meal (status eaten, with planMealId). */
  @IsOptional() @IsBoolean() asPlanned?: boolean;
  @clean(120) @IsString() @MinLength(1) @MaxLength(120) name: string;
  @IsOptional() @IsString() @Matches(HHMM) time?: string;
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(40)
  @ValidateNested({ each: true })
  @Type(() => FoodItemDto)
  items?: FoodItemDto[];
  @clean(1000) @IsOptional() @IsString() @MaxLength(1000) notes?: string;
  /** Which alternative was eaten for plan items like "tea or coffee" (with asPlanned). */
  @IsOptional() @IsArray() @ArrayMaxSize(20) @IsString({ each: true }) @MaxLength(120, { each: true }) choices?: string[];
}
