import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Post, Query } from '@nestjs/common';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { CreateFoodDto, SavedMealDto } from './dto/food.dto.js';
import { FoodsService } from './foods.service.js';

@Controller('foods')
export class FoodsController {
  constructor(private readonly foods: FoodsService) {}

  /** ?q= Arabic or English name (optional). */
  @Get()
  search(@CurrentUser() user: AuthUser, @Query('q') q?: string) {
    return this.foods.search(user, typeof q === 'string' ? q : undefined);
  }

  @Post()
  create(@CurrentUser() user: AuthUser, @Body() dto: CreateFoodDto) {
    return this.foods.createCustom(user, dto);
  }

  @Get('saved-meals')
  listSaved(@CurrentUser() user: AuthUser) {
    return this.foods.listSaved(user);
  }

  @Post('saved-meals')
  createSaved(@CurrentUser() user: AuthUser, @Body() dto: SavedMealDto) {
    return this.foods.createSaved(user, dto);
  }

  @Delete('saved-meals/:id')
  @HttpCode(HttpStatus.NO_CONTENT)
  deleteSaved(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.foods.deleteSaved(user, id);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.foods.deleteCustom(user, id);
  }
}
