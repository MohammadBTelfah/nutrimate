import { IsDateString, IsInt, IsOptional, Max, Min } from 'class-validator';

export class StartFastDto {
  @IsInt() @Min(1) @Max(72) targetHours: number;
  /** When the fast began (ISO time); defaults to now. Up to 48 h in the past. */
  @IsOptional() @IsDateString({ strict: true }) startedAt?: string;
}

export class EndFastDto {
  /** When it ended (ISO time); defaults to now. */
  @IsOptional() @IsDateString({ strict: true }) endedAt?: string;
}
