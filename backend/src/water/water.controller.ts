import { Body, Controller, Delete, Get, Param, Post, Put, Query } from '@nestjs/common';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { AddWaterDto, WaterGoalDto } from './dto/water.dto.js';
import { WaterService } from './water.service.js';

@Controller('water')
export class WaterController {
  constructor(private readonly water: WaterService) {}

  @Get()
  day(@CurrentUser() user: AuthUser, @Query('date') date: string) {
    return this.water.day(user, date);
  }

  @Get('history')
  history(@CurrentUser() user: AuthUser, @Query('from') from: string, @Query('to') to: string) {
    return this.water.history(user, from, to);
  }

  @Post()
  add(@CurrentUser() user: AuthUser, @Body() dto: AddWaterDto) {
    return this.water.add(user, dto);
  }

  @Put('goal')
  goal(@CurrentUser() user: AuthUser, @Body() dto: WaterGoalDto) {
    return this.water.setGoal(user, dto.goalMl);
  }

  /** Returns the updated day. */
  @Delete(':id')
  remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.water.remove(user, id);
  }
}
