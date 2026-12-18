import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Module, Param, Post, Query } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { BodyReport, BodyReportSchema } from '../body-reports/body-report.schema.js';
import { HealthProfile, HealthProfileSchema } from '../profiles/health-profile.schema.js';
import { UsersModule } from '../users/users.module.js';
import { CreateMeasurementDto } from './dto/measurement.dto.js';
import { HealthMeasurement, HealthMeasurementSchema } from './measurement.schema.js';
import { MeasurementsService } from './measurements.service.js';

@Controller('measurements')
export class MeasurementsController {
  constructor(private readonly measurements: MeasurementsService) {}

  /** ?metric=weight&from=YYYY-MM-DD (from omitted = all time). */
  @Get('series')
  series(@CurrentUser() user: AuthUser, @Query('metric') metric: string, @Query('from') from?: string) {
    return this.measurements.series(user, metric, from);
  }

  @Post()
  create(@CurrentUser() user: AuthUser, @Body() dto: CreateMeasurementDto) {
    return this.measurements.create(user, dto);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.measurements.remove(user, id);
  }
}

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: HealthMeasurement.name, schema: HealthMeasurementSchema },
      { name: BodyReport.name, schema: BodyReportSchema },
      { name: HealthProfile.name, schema: HealthProfileSchema },
    ]),
    UsersModule,
  ],
  controllers: [MeasurementsController],
  providers: [MeasurementsService],
})
export class MeasurementsModule {}
