import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { BodyReport, BodyReportSchema } from '../body-reports/body-report.schema.js';
import { MealLog, MealLogSchema } from '../meal-logs/meal-log.schema.js';
import { HealthMeasurement, HealthMeasurementSchema } from '../measurements/measurement.schema.js';
import { NutritionPlan, NutritionPlanSchema } from '../plans/plan.schema.js';
import { HealthProfile, HealthProfileSchema } from '../profiles/health-profile.schema.js';
import { UsersModule } from '../users/users.module.js';
import { WaterModule } from '../water/water.module.js';
import { AiQuotaService, AiUsage, AiUsageSchema } from './ai-usage.js';
import { AssistantController } from './assistant.controller.js';
import { AssistantService } from './assistant.service.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: HealthProfile.name, schema: HealthProfileSchema },
      { name: NutritionPlan.name, schema: NutritionPlanSchema },
      { name: MealLog.name, schema: MealLogSchema },
      { name: HealthMeasurement.name, schema: HealthMeasurementSchema },
      { name: AiUsage.name, schema: AiUsageSchema },
      { name: BodyReport.name, schema: BodyReportSchema },
    ]),
    UsersModule,
    WaterModule,
  ],
  controllers: [AssistantController],
  providers: [AssistantService, AiQuotaService],
})
export class AssistantModule {}
