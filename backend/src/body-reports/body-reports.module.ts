import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { HealthProfile, HealthProfileSchema } from '../profiles/health-profile.schema.js';
import { UsersModule } from '../users/users.module.js';
import { BodyReport, BodyReportSchema } from './body-report.schema.js';
import { BodyReportsController } from './body-reports.controller.js';
import { BodyReportsService } from './body-reports.service.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: BodyReport.name, schema: BodyReportSchema },
      { name: HealthProfile.name, schema: HealthProfileSchema },
    ]),
    UsersModule,
  ],
  controllers: [BodyReportsController],
  providers: [BodyReportsService],
})
export class BodyReportsModule {}
