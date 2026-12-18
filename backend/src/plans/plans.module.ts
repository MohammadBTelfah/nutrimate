import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { HealthProfile, HealthProfileSchema } from '../profiles/health-profile.schema.js';
import { UsersModule } from '../users/users.module.js';
import { PlanExtractorService } from './plan-extractor.service.js';
import { NutritionPlan, NutritionPlanSchema } from './plan.schema.js';
import { PlansController } from './plans.controller.js';
import { PlansService } from './plans.service.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: NutritionPlan.name, schema: NutritionPlanSchema },
      { name: HealthProfile.name, schema: HealthProfileSchema },
    ]),
    UsersModule,
  ],
  controllers: [PlansController],
  providers: [PlansService, PlanExtractorService],
})
export class PlansModule {}
