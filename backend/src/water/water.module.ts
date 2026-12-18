import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { HealthProfile, HealthProfileSchema } from '../profiles/health-profile.schema.js';
import { UsersModule } from '../users/users.module.js';
import { WaterController } from './water.controller.js';
import { UserPreferences, UserPreferencesSchema, WaterLog, WaterLogSchema } from './water.schema.js';
import { WaterService } from './water.service.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: WaterLog.name, schema: WaterLogSchema },
      { name: UserPreferences.name, schema: UserPreferencesSchema },
      { name: HealthProfile.name, schema: HealthProfileSchema },
    ]),
    UsersModule,
  ],
  controllers: [WaterController],
  providers: [WaterService],
  exports: [WaterService],
})
export class WaterModule {}
