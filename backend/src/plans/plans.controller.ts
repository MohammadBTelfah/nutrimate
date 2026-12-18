import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Put,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { Throttle } from '@nestjs/throttler';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { ConfirmPlanDto, UpdateCycleDto, ActivateDto, UpdateScheduleDto } from './dto/confirm-plan.dto.js';
import { PlansService, type UploadedPlanFile } from './plans.service.js';

/** Files stay in memory (multer default without `dest`). Hard ceiling for multer; the configured PLAN_MAX_UPLOAD_MB is enforced in the service. */
const MULTER_MAX_BYTES = 25 * 1024 * 1024;

@Controller('plans')
export class PlansController {
  constructor(private readonly plans: PlansService) {}

  @Get()
  list(@CurrentUser() user: AuthUser) {
    return this.plans.list(user);
  }

  @Get('active')
  active(@CurrentUser() user: AuthUser) {
    return this.plans.active(user);
  }

  @Get(':id')
  get(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.plans.get(user, id);
  }

  /** multipart/form-data with one `file` field (PDF, JPEG or PNG). Returns 202; poll GET /plans/:id. */
  @Post()
  @HttpCode(HttpStatus.ACCEPTED)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @UseInterceptors(
    FileInterceptor('file', {
      limits: { fileSize: MULTER_MAX_BYTES, files: 1, fields: 0, parts: 1 },
    }),
  )
  upload(@CurrentUser() user: AuthUser, @UploadedFile() file: UploadedPlanFile | undefined) {
    return this.plans.upload(user, file);
  }

  /** A plan typed in by the user (no file, no AI). Same body as confirm. */
  @Post('manual')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  createManual(@CurrentUser() user: AuthUser, @Body() dto: ConfirmPlanDto) {
    return this.plans.createManual(user, dto);
  }

  @Post(':id/retry')
  @HttpCode(HttpStatus.ACCEPTED)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  retry(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.plans.retry(user, id);
  }

  @Post(':id/confirm')
  @HttpCode(HttpStatus.OK)
  confirm(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: ConfirmPlanDto) {
    return this.plans.confirm(user, id, dto);
  }

  @Post(':id/activate')
  @HttpCode(HttpStatus.OK)
  activate(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: ActivateDto) {
    return this.plans.activate(user, id, dto.cycleStart);
  }

  @Put(':id/schedule')
  schedule(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: UpdateScheduleDto) {
    return this.plans.updateSchedule(user, id, dto);
  }

  @Put(':id/cycle')
  cycle(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: UpdateCycleDto) {
    return this.plans.updateCycle(user, id, dto);
  }

  /** Short-lived signed URL for the original file. */
  @Get(':id/file')
  file(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.plans.fileUrl(user, id);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.plans.remove(user, id);
  }
}
