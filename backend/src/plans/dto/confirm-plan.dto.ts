import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Length,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';
import { HHMM, cleanText } from '../../common/sanitize.js';
import { DAY_RE } from '../../common/day.js';
import { MAX_DAYS, MAX_ITEMS, MAX_MEALS } from '../plan-rules.js';

const clean = (max: number) => Transform(({ value }) => (typeof value === 'string' ? (cleanText(value, max) ?? '') : value));
const optClean = (max: number) =>
  Transform(({ value }) => (typeof value === 'string' ? cleanText(value, max) : value));
const amount = (max: number) => [IsOptional(), IsNumber({ maxDecimalPlaces: 2 }), Min(0), Max(max)];
const apply = (ds: PropertyDecorator[]): PropertyDecorator => (t, k) => ds.forEach((d) => d(t, k));

export class PlanItemDto {
  @clean(200) @IsString() @Length(1, 200) name: string;
  @apply(amount(100_000)) quantity?: number;
  @optClean(40) @IsOptional() @IsString() @MaxLength(40) unit?: string;
  @optClean(500) @IsOptional() @IsString() @MaxLength(500) notes?: string;
}

export class PlanMealDto {
  @clean(120) @IsString() @Length(1, 120) name: string;
  @IsOptional() @IsInt() @Min(1) @Max(MAX_DAYS) day?: number;
  @IsOptional() @Matches(HHMM) time?: string;
  @IsArray() @ArrayMaxSize(MAX_ITEMS) @ValidateNested({ each: true }) @Type(() => PlanItemDto)
  items: PlanItemDto[];
  @optClean(1000) @IsOptional() @IsString() @MaxLength(1000) instructions?: string;
  @apply(amount(10_000)) calories?: number;
  @apply(amount(1_000)) proteinG?: number;
  @apply(amount(2_000)) carbsG?: number;
  @apply(amount(1_000)) fatG?: number;
}

export class TotalsDto {
  @apply(amount(20_000)) calories?: number;
  @apply(amount(2_000)) proteinG?: number;
  @apply(amount(4_000)) carbsG?: number;
  @apply(amount(2_000)) fatG?: number;
}

/** The user's reviewed version of the AI draft. Only the user's own edits are saved. */
export class ConfirmPlanDto {
  @clean(120) @IsString() @Length(1, 120) title: string;
  @IsArray() @ArrayMinSize(1) @ArrayMaxSize(MAX_MEALS) @ValidateNested({ each: true }) @Type(() => PlanMealDto)
  meals: PlanMealDto[];
  @IsOptional() @ValidateNested() @Type(() => TotalsDto) dailyTotals?: TotalsDto;
  @optClean(2000) @IsOptional() @IsString() @MaxLength(2000) notes?: string;
  @IsOptional() @IsBoolean() activate?: boolean;
  @IsOptional() @Matches(DAY_RE) cycleStart?: string;
}

export class ActivateDto {
  /** Local date the plan starts on (day 1); defaults to keeping its current start. */
  @IsOptional() @Matches(DAY_RE) cycleStart?: string;
}

export class UpdateCycleDto {
  /** Local date counted as day 1 of the plan. */
  @Matches(DAY_RE) start: string;
}

export class MealTimeDto {
  @IsString() @Matches(/^[a-f0-9]{24}$/) mealId: string;
  /** null clears the custom time (falls back to the plan's time). */
  @IsOptional() @Matches(HHMM) time?: string | null;
}

export class UpdateScheduleDto {
  @IsArray() @ArrayMinSize(1) @ArrayMaxSize(MAX_MEALS) @ValidateNested({ each: true }) @Type(() => MealTimeDto)
  meals: MealTimeDto[];
}
