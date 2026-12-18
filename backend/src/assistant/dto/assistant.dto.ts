import { Type } from 'class-transformer';
import { ArrayMaxSize, ArrayMinSize, IsArray, IsIn, IsNumber, IsOptional, IsString, Matches, Max, MaxLength, Min, MinLength, ValidateNested } from 'class-validator';
import { HHMM } from '../../common/sanitize.js';
import { DAY_RE } from '../../common/day.js';

export const LANGS = ['ar', 'en'] as const;
export type Lang = (typeof LANGS)[number];

export class ChatTurnDto {
  @IsIn(['user', 'assistant']) role: 'user' | 'assistant';
  @IsString() @MinLength(1) @MaxLength(2000) content: string;
}

export class ChatDto {
  /** The conversation so far, oldest first, ending with the user's new message. Nothing is stored. */
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(20)
  @ValidateNested({ each: true })
  @Type(() => ChatTurnDto)
  messages: ChatTurnDto[];
  /** The user's local day and time, for "today". */
  @IsString() @Matches(DAY_RE) date: string;
  @IsOptional() @IsString() @Matches(HHMM) time?: string;
  @IsIn(LANGS) lang: Lang;
}

export class FoodSwapDto {
  @IsString() @MinLength(1) @MaxLength(200) food: string;
  @IsOptional() @IsNumber({ maxDecimalPlaces: 2 }) @Min(0) @Max(5000) amount?: number;
  @IsOptional() @IsString() @MaxLength(40) unit?: string;
  @IsIn(LANGS) lang: Lang;
}

export class GeneratePlanDto {
  @IsIn(LANGS) lang: Lang;
}

export class ExplainReportDto {
  @IsIn(LANGS) lang: Lang;
}

export class InsightsDto {
  /** Last day of the week to summarize (the user's local today). */
  @IsString() @Matches(DAY_RE) to: string;
  @IsIn(LANGS) lang: Lang;
}
