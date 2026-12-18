import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Post, Put, Query } from '@nestjs/common';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { MealLogDto } from './dto/meal-log.dto.js';
import { MealLogsService } from './meal-logs.service.js';

@Controller('meal-logs')
export class MealLogsController {
  constructor(private readonly logs: MealLogsService) {}

  @Get()
  day(@CurrentUser() user: AuthUser, @Query('date') date: string) {
    return this.logs.day(user, date);
  }

  @Post()
  save(@CurrentUser() user: AuthUser, @Body() dto: MealLogDto) {
    return this.logs.save(user, dto);
  }

  @Put(':id')
  update(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: MealLogDto) {
    return this.logs.update(user, id, dto);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.logs.remove(user, id);
  }
}
