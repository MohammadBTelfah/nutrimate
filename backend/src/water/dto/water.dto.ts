import { IsInt, IsString, Matches, Max, Min, ValidateIf } from 'class-validator';
import { DAY_RE } from '../../common/day.js';

export class AddWaterDto {
  @IsString() @Matches(DAY_RE) date: string;
  @IsInt() @Min(1) @Max(5000) ml: number;
}

export class WaterGoalDto {
  /** null clears the goal. */
  @ValidateIf((o: WaterGoalDto) => o.goalMl !== null) @IsInt() @Min(250) @Max(10_000) goalMl: number | null;
}
