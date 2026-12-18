import { Controller, Get, Module, Query } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { CurrentUser } from '../auth/auth.guard.js';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { BodyReport, BodyReportSchema } from '../body-reports/body-report.schema.js';
import { MealLog, MealLogSchema } from '../meal-logs/meal-log.schema.js';
import { HealthMeasurement, HealthMeasurementSchema } from '../measurements/measurement.schema.js';
import { NutritionPlan, NutritionPlanSchema } from '../plans/plan.schema.js';
import { HealthProfile, HealthProfileSchema } from '../profiles/health-profile.schema.js';
import { UsersModule } from '../users/users.module.js';
import { WaterModule } from '../water/water.module.js';
import { DashboardService } from './dashboard.service.js';

@Controller('dashboard')
export class DashboardController {
  constructor(private readonly dashboard: DashboardService) {}

  /** ?date=YYYY-MM-DD&time=HH:mm (the user's local day and time). */
  @Get()
  get(@CurrentUser() user: AuthUser, @Query('date') date: string, @Query('time') time?: string) {
    return this.dashboard.get(user, date, time);
  }

  /** ?date=YYYY-MM-DD: last 7 days of plan adherence and the on-plan streak. */
  @Get('adherence')
  adherence(@CurrentUser() user: AuthUser, @Query('date') date: string) {
    return this.dashboard.adherence(user, date);
  }
}

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: HealthProfile.name, schema: HealthProfileSchema },
      { name: NutritionPlan.name, schema: NutritionPlanSchema },
      { name: MealLog.name, schema: MealLogSchema },
      { name: BodyReport.name, schema: BodyReportSchema },
      { name: HealthMeasurement.name, schema: HealthMeasurementSchema },
    ]),
    UsersModule,
    WaterModule,
  ],
  controllers: [DashboardController],
  providers: [DashboardService],
})
export class DashboardModule {}
