import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { UsersModule } from '../users/users.module.js';
import { Fast, FastSchema } from './fast.schema.js';
import { FastingController } from './fasting.controller.js';
import { FastingService } from './fasting.service.js';

@Module({
  imports: [MongooseModule.forFeature([{ name: Fast.name, schema: FastSchema }]), UsersModule],
  controllers: [FastingController],
  providers: [FastingService],
})
export class FastingModule {}
