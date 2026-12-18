import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { FoodsModule } from '../foods/foods.module.js';
import { NutritionPlan, NutritionPlanSchema } from '../plans/plan.schema.js';
import { UsersModule } from '../users/users.module.js';
import { MealLog, MealLogSchema } from './meal-log.schema.js';
import { MealLogsController } from './meal-logs.controller.js';
import { MealLogsService } from './meal-logs.service.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: MealLog.name, schema: MealLogSchema },
      { name: NutritionPlan.name, schema: NutritionPlanSchema },
    ]),
    FoodsModule,
    UsersModule,
  ],
  controllers: [MealLogsController],
  providers: [MealLogsService],
})
export class MealLogsModule {}
