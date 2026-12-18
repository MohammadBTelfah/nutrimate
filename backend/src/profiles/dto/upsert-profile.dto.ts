import { Transform } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsDateString,
  IsIn,
  IsNumber,
  IsString,
  Length,
  Matches,
  Max,
  MaxLength,
  Min,
  Validate,
  ValidatorConstraint,
  type ValidatorConstraintInterface,
} from 'class-validator';
import { ACTIVITY_LEVELS, GENDERS, GOALS, ageOn, type ActivityLevel, type Gender, type Goal } from '../health-calculations.js';

const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;
// Strip control chars and angle brackets; values are stored, never rendered as HTML.
const clean = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.replace(/[\u0000-\u001f<>]/g, '').trim() : value;
const cleanList = ({ value }: { value: unknown }) =>
  Array.isArray(value)
    ? [...new Set(value.map((v) => clean({ value: v })).filter((v) => typeof v === 'string' && v.length > 0))]
    : value;

@ValidatorConstraint({ name: 'adultAge' })
class AgeRange implements ValidatorConstraintInterface {
  validate(v: string) {
    const d = new Date(v);
    if (Number.isNaN(d.getTime())) return false;
    const age = ageOn(d);
    return age >= 16 && age <= 100;
  }
  defaultMessage() {
    return 'age must be between 16 and 100';
  }
}

export class UpsertProfileDto {
  @Transform(clean) @IsString() @Length(1, 100) fullName: string;

  @IsDateString({ strict: true }) @Validate(AgeRange) dateOfBirth: string;

  @IsIn(GENDERS) gender: Gender;

  @IsNumber({ maxDecimalPlaces: 1 }) @Min(100) @Max(250) heightCm: number;
  @IsNumber({ maxDecimalPlaces: 1 }) @Min(30) @Max(300) weightKg: number;
  @IsNumber({ maxDecimalPlaces: 1 }) @Min(30) @Max(300) targetWeightKg: number;

  @IsIn(ACTIVITY_LEVELS) activityLevel: ActivityLevel;
  @IsIn(GOALS) goal: Goal;

  @Transform(cleanList) @IsArray() @ArrayMaxSize(30) @IsString({ each: true }) @MaxLength(60, { each: true })
  dietaryPreferences: string[] = [];

  @Transform(cleanList) @IsArray() @ArrayMaxSize(30) @IsString({ each: true }) @MaxLength(60, { each: true })
  allergies: string[] = [];

  @Transform(cleanList) @IsArray() @ArrayMaxSize(30) @IsString({ each: true }) @MaxLength(60, { each: true })
  intolerances: string[] = [];

  @Transform(cleanList) @IsArray() @ArrayMaxSize(30) @IsString({ each: true }) @MaxLength(60, { each: true })
  medicalConditions: string[] = [];

  @Matches(HHMM) sleepTime: string;
  @Matches(HHMM) wakeTime: string;
}
