import { IsIn, IsNumber, IsOptional, IsString, Matches, Max, MaxLength, Min } from 'class-validator';
import { DAY_RE } from '../../common/day.js';
import { clean } from '../../foods/dto/food.dto.js';
import {
  INPUT_UNITS,
  type InputUnit,
  MEASUREMENT_SOURCES,
  MEASUREMENT_TYPE_KEYS,
  type MeasurementSource,
  type MeasurementType,
} from '../measurement.schema.js';

export class CreateMeasurementDto {
  @IsIn(MEASUREMENT_TYPE_KEYS) type: MeasurementType;
  @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) @Max(1000) value: number;
  @IsIn(INPUT_UNITS) unit: InputUnit;
  @IsString() @Matches(DAY_RE) date: string;
  @IsIn(MEASUREMENT_SOURCES) source: MeasurementSource;
  @clean(500) @IsOptional() @IsString() @MaxLength(500) note?: string;
}
