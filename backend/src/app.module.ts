import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { MongooseModule } from '@nestjs/mongoose';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { type Env, validateEnv } from './config/env.validation.js';
import { AccountModule } from './account/account.module.js';
import { AuthModule } from './auth/auth.module.js';
import { BodyReportsModule } from './body-reports/body-reports.module.js';
import { DashboardModule } from './dashboard/dashboard.module.js';
import { FoodsModule } from './foods/foods.module.js';
import { MealLogsModule } from './meal-logs/meal-logs.module.js';
import { MeasurementsModule } from './measurements/measurements.module.js';
import { WaterModule } from './water/water.module.js';
import { ProgressPhotosModule } from './progress-photos/progress-photos.module.js';
import { HealthModule } from './health/health.module.js';
import { AiModule } from './ai/document-ai.service.js';
import { AssistantModule } from './assistant/assistant.module.js';
import { FastingModule } from './fasting/fasting.module.js';
import { PlansModule } from './plans/plans.module.js';
import { StorageModule } from './storage/storage.module.js';
import { ProfilesModule } from './profiles/profiles.module.js';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true, cache: true, validate: validateEnv }),
    MongooseModule.forRootAsync({
      inject: [ConfigService],
      useFactory: (config: ConfigService<Env, true>) => ({
        uri: config.get('MONGODB_URI', { infer: true }),
        autoIndex: config.get('NODE_ENV', { infer: true }) !== 'production',
        serverSelectionTimeoutMS: 10_000,
      }),
    }),
    ThrottlerModule.forRootAsync({
      inject: [ConfigService],
      useFactory: (config: ConfigService<Env, true>) => [
        {
          ttl: config.get('THROTTLE_TTL_MS', { infer: true }),
          limit: config.get('THROTTLE_LIMIT', { infer: true }),
        },
      ],
    }),
    AuthModule,
    AccountModule,
    StorageModule,
    AiModule,
    AssistantModule,
    FastingModule,
    HealthModule,
    ProfilesModule,
    PlansModule,
    BodyReportsModule,
    FoodsModule,
    MealLogsModule,
    WaterModule,
    ProgressPhotosModule,
    DashboardModule,
    MeasurementsModule,
  ],
  providers: [{ provide: APP_GUARD, useClass: ThrottlerGuard }],
})
export class AppModule {}
