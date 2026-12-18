import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Post } from '@nestjs/common';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { EndFastDto, StartFastDto } from './dto/fast.dto.js';
import { FastingService } from './fasting.service.js';

@Controller('fasting')
export class FastingController {
  constructor(private readonly fasting: FastingService) {}

  @Get()
  state(@CurrentUser() user: AuthUser) {
    return this.fasting.state(user);
  }

  @Post()
  start(@CurrentUser() user: AuthUser, @Body() dto: StartFastDto) {
    return this.fasting.start(user, dto);
  }

  @Post(':id/end')
  @HttpCode(HttpStatus.OK)
  end(@CurrentUser() user: AuthUser, @Param('id') id: string, @Body() dto: EndFastDto) {
    return this.fasting.end(user, id, dto);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  async remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    await this.fasting.remove(user, id);
  }
}
