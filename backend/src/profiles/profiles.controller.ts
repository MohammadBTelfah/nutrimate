import { Body, Controller, Get, Put } from '@nestjs/common';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { UpsertProfileDto } from './dto/upsert-profile.dto.js';
import { ProfilesService } from './profiles.service.js';

@Controller('profile')
export class ProfilesController {
  constructor(private readonly profiles: ProfilesService) {}

  @Get()
  get(@CurrentUser() user: AuthUser) {
    return this.profiles.get(user);
  }

  @Put()
  upsert(@CurrentUser() user: AuthUser, @Body() dto: UpsertProfileDto) {
    return this.profiles.upsert(user, dto);
  }
}
