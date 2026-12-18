import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Post, UploadedFile, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { Throttle } from '@nestjs/throttler';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import type { UploadedFileLike } from '../storage/upload-validation.js';
import { BodyReportsService } from './body-reports.service.js';
import { ConfirmReportDto } from './dto/confirm-report.dto.js';

@Controller('body-reports')
export class BodyReportsController {
  constructor(private readonly reports: BodyReportsService) {}

  @Get()
  list(@CurrentUser() user: AuthUser) {
    return this.reports.list(user);
  }

  @Get(':id')
  get(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.reports.get(user, id);
  }

  /** multipart/form-data, one `file` field (PDF/JPEG/PNG). 202; poll GET /body-reports/:id. */
  @Post()
  @HttpCode(HttpStatus.ACCEPTED)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 25 * 1024 * 1024, files: 1, fields: 0, parts: 1 } }))
  upload(@CurrentUser() user: AuthUser, @UploadedFile() file: UploadedFileLike | undefined) {
    return this.reports.upload(user, file);
  }

  @Post('manual')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  createManual(@CurrentUser() user: AuthUser, @Body() dto: ConfirmReportDto) {
    return this.reports.createManual(user, dto);
  }

  @Post(':id/retry')
  @HttpCode(HttpStatus.ACCEPTED)
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  retry(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.reports.retry(user, id);
  }

  @Post(':id/confirm')
  @HttpCode(HttpStatus.OK)
  confirm(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: ConfirmReportDto) {
    return this.reports.confirm(user, id, dto);
  }

  /** Short-lived signed URL to view the original report. */
  @Get(':id/file')
  file(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.reports.fileUrl(user, id);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.reports.remove(user, id);
  }
}
