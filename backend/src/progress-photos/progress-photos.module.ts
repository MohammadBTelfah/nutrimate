import { Controller, Delete, Get, HttpCode, HttpStatus, Module, Param, Post, Query, UploadedFile, UseInterceptors } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { FileInterceptor } from '@nestjs/platform-express';
import { Throttle } from '@nestjs/throttler';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import type { UploadedFileLike } from '../storage/upload-validation.js';
import { UsersModule } from '../users/users.module.js';
import { ProgressPhoto, ProgressPhotoSchema } from './progress-photo.schema.js';
import { ProgressPhotosService } from './progress-photos.service.js';

@Controller('progress-photos')
export class ProgressPhotosController {
  constructor(private readonly photos: ProgressPhotosService) {}

  /** Newest first, each with a short-lived private link. */
  @Get()
  list(@CurrentUser() user: AuthUser) {
    return this.photos.list(user);
  }

  /** multipart "file" (JPEG/PNG/WebP ≤5 MB), ?date=YYYY-MM-DD (the user's local day). */
  @Post()
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024, files: 1, fields: 0, parts: 1 } }))
  upload(@CurrentUser() user: AuthUser, @UploadedFile() file: UploadedFileLike | undefined, @Query('date') date: string) {
    return this.photos.upload(user, file, date);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.photos.remove(user, id);
  }
}

@Module({
  imports: [MongooseModule.forFeature([{ name: ProgressPhoto.name, schema: ProgressPhotoSchema }]), UsersModule],
  controllers: [ProgressPhotosController],
  providers: [ProgressPhotosService],
})
export class ProgressPhotosModule {}
