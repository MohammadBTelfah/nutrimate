import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import type { Model } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { UsersService } from '../users/users.service.js';
import type { UpsertProfileDto } from './dto/upsert-profile.dto.js';
import { computeEstimates, type HealthEstimates } from './health-calculations.js';
import { HealthProfile } from './health-profile.schema.js';

export interface ProfileResponse {
  profile: Omit<HealthProfile, 'user' | 'dateOfBirth'> & { dateOfBirth: string };
  estimates: HealthEstimates;
}

@Injectable()
export class ProfilesService {
  constructor(
    @InjectModel(HealthProfile.name) private readonly profiles: Model<HealthProfile>,
    private readonly users: UsersService,
  ) {}

  async get(auth: AuthUser): Promise<ProfileResponse> {
    const user = await this.users.resolve(auth);
    const doc = await this.profiles.findOne({ user: user._id }).lean().exec();
    if (!doc) throw new NotFoundException({ code: 'PROFILE_NOT_FOUND' });
    return this.toResponse(doc);
  }

  async upsert(auth: AuthUser, dto: UpsertProfileDto): Promise<ProfileResponse> {
    const user = await this.users.resolve(auth);
    const doc = await this.profiles
      .findOneAndUpdate(
        { user: user._id },
        { $set: { ...dto, dateOfBirth: new Date(dto.dateOfBirth) }, $setOnInsert: { user: user._id } },
        { upsert: true, new: true, runValidators: true },
      )
      .lean()
      .orFail()
      .exec();
    return this.toResponse(doc);
  }

  private toResponse(doc: HealthProfile & { _id?: unknown; __v?: unknown }): ProfileResponse {
    const { user: _u, _id, __v, ...rest } = doc;
    return {
      profile: { ...rest, dateOfBirth: doc.dateOfBirth.toISOString().slice(0, 10) },
      estimates: computeEstimates(doc),
    };
  }
}
