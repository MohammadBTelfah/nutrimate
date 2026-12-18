import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsIn,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
  Min,
  Max,
  ValidateNested,
} from 'class-validator';
import { cleanText } from '../../common/sanitize.js';
import { ALL_KEYS, MAX_MEASUREMENTS } from '../metrics.js';

const optClean = (max: number) =>
  Transform(({ value }) => (typeof value === 'string' ? cleanText(value, max) : value));

export class MeasurementDto {
  @IsString() @IsIn(ALL_KEYS) key: string;
  /** Required for key "other". */
  @optClean(60) @IsOptional() @IsString() @MaxLength(60) label?: string;
  /** Negative only for weight/fat/muscle control; ranges per metric are checked in the service. */
  @IsNumber({ maxDecimalPlaces: 2 }) @Min(-100_000) @Max(100_000) value: number;
  /** Normal range printed by the device (kept from the AI reading). */
  @IsOptional() @IsNumber({ maxDecimalPlaces: 2 }) @Min(-100_000) @Max(100_000) low?: number;
  @IsOptional() @IsNumber({ maxDecimalPlaces: 2 }) @Min(-100_000) @Max(100_000) high?: number;
  /** Only used for key "other"; known metrics always use their canonical unit. */
  @optClean(20) @IsOptional() @IsString() @MaxLength(20) unit?: string;
}

/** The user's confirmed version of a report (or a manual entry). */
export class ConfirmReportDto {
  @IsString() @Matches(/^\d{4}-\d{2}-\d{2}$/) visitDate: string;
  @optClean(80) @IsOptional() @IsString() @MaxLength(80) device?: string;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(MAX_MEASUREMENTS)
  @ValidateNested({ each: true })
  @Type(() => MeasurementDto)
  measurements: MeasurementDto[];
  @optClean(2000) @IsOptional() @IsString() @MaxLength(2000) notes?: string;
}
