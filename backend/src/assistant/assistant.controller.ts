import { Body, Controller, HttpCode, HttpStatus, Param, Post, Query, UploadedFile, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { Throttle } from '@nestjs/throttler';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { CurrentUser } from '../auth/auth.guard.js';
import type { UploadedFileLike } from '../storage/upload-validation.js';
import { AssistantService } from './assistant.service.js';
import { ChatDto, ExplainReportDto, FoodSwapDto, GeneratePlanDto, InsightsDto } from './dto/assistant.dto.js';

@Controller('assistant')
export class AssistantController {
  constructor(private readonly assistant: AssistantService) {}

  /** multipart "file" (JPEG/PNG/WebP ≤5 MB), ?lang=ar|en. Returns estimates for review; nothing is saved. */
  @Post('meal-photo')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1, fields: 0, parts: 1 } }))
  mealPhoto(@CurrentUser() user: AuthUser, @UploadedFile() file: UploadedFileLike | undefined, @Query('lang') lang: string) {
    return this.assistant.mealPhoto(user, file, lang);
  }

  @Post('chat')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  chat(@CurrentUser() user: AuthUser, @Body() dto: ChatDto) {
    return this.assistant.chat(user, dto);
  }

  /** A 7-day AI plan modeled on the last dietitian plan; saved as an inactive plan marked AI-made. */
  @Post('plans/generate')
  @HttpCode(HttpStatus.CREATED)
  @Throttle({ default: { limit: 2, ttl: 60_000 } })
  generatePlan(@CurrentUser() user: AuthUser, @Body() dto: GeneratePlanDto) {
    return this.assistant.generatePlan(user, dto);
  }

  /** Swaps for one food with similar calories and protein (AI estimates; nothing is saved). */
  @Post('food-swap')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  foodSwap(@CurrentUser() user: AuthUser, @Body() dto: FoodSwapDto) {
    return this.assistant.foodSwap(user, dto);
  }

  /** AI calorie estimates for a confirmed plan's meals that have none written (saved on the plan). */
  @Post('plans/:id/estimate')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 3, ttl: 60_000 } })
  estimatePlan(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.assistant.estimatePlan(user, id);
  }

  /** Explains a confirmed body report (cached per language). */
  @Post('body-report/:id/explain')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  explain(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: ExplainReportDto) {
    return this.assistant.explainReport(user, id, dto.lang);
  }

  @Post('insights')
  @HttpCode(HttpStatus.OK)
  @Throttle({ default: { limit: 3, ttl: 60_000 } })
  insights(@CurrentUser() user: AuthUser, @Body() dto: InsightsDto) {
    return this.assistant.insights(user, dto);
  }
}
