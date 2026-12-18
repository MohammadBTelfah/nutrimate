import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { UsersService } from '../users/users.service.js';
import type { EndFastDto, StartFastDto } from './dto/fast.dto.js';
import { Fast } from './fast.schema.js';

const MAX_BACKDATE_MS = 48 * 3600_000;
/** Allowed clock difference between the phone and the server. */
const SKEW_MS = 5 * 60_000;

type FastDoc = Fast & { _id: Types.ObjectId };

@Injectable()
export class FastingService {
  constructor(
    @InjectModel(Fast.name) private readonly fasts: Model<Fast>,
    private readonly users: UsersService,
  ) {}

  /** The running fast (if any) and the last 30 finished ones. */
  async state(auth: AuthUser) {
    const user = await this.users.resolve(auth);
    const [current, history] = await Promise.all([
      this.fasts.findOne({ user: user._id, endedAt: null }).lean<FastDoc>().exec(),
      this.fasts.find({ user: user._id, endedAt: { $ne: null } }).sort({ startedAt: -1 }).limit(30).lean<FastDoc[]>().exec(),
    ]);
    return { current: current ? this.toResponse(current) : null, history: history.map((f) => this.toResponse(f)) };
  }

  async start(auth: AuthUser, dto: StartFastDto, now = new Date()) {
    const user = await this.users.resolve(auth);
    const startedAt = dto.startedAt ? new Date(dto.startedAt) : now;
    if (startedAt.getTime() > now.getTime() + SKEW_MS || startedAt.getTime() < now.getTime() - MAX_BACKDATE_MS) {
      throw new BadRequestException({ code: 'INVALID_START' });
    }
    try {
      const doc = await this.fasts.create({ user: user._id, startedAt, targetHours: dto.targetHours, endedAt: null });
      return this.toResponse(doc.toObject() as FastDoc);
    } catch (err) {
      if ((err as { code?: number }).code === 11000) throw new ConflictException({ code: 'FAST_RUNNING' });
      throw err;
    }
  }

  async end(auth: AuthUser, id: string, dto: EndFastDto, now = new Date()) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (doc.endedAt) throw new ConflictException({ code: 'FAST_ENDED' });
    const endedAt = dto.endedAt ? new Date(dto.endedAt) : now;
    if (endedAt.getTime() > now.getTime() + SKEW_MS || endedAt <= doc.startedAt) throw new BadRequestException({ code: 'INVALID_END' });
    doc.endedAt = endedAt;
    await doc.save();
    return this.toResponse(doc.toObject() as FastDoc);
  }

  async remove(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    await doc.deleteOne();
  }

  private async owned(userId: Types.ObjectId, id: string) {
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'FAST_NOT_FOUND' });
    const doc = await this.fasts.findOne({ _id: id, user: userId }).exec();
    if (!doc) throw new NotFoundException({ code: 'FAST_NOT_FOUND' });
    return doc;
  }

  private toResponse(f: FastDoc) {
    return {
      id: f._id.toString(),
      startedAt: f.startedAt.toISOString(),
      targetHours: f.targetHours,
      endedAt: f.endedAt ? f.endedAt.toISOString() : null,
    };
  }
}
