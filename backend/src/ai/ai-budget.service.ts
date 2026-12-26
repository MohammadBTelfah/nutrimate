import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectModel, Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import type { Model } from 'mongoose';
import type { Env } from '../config/env.validation.js';

/** Total AI spend of all users in one UTC day. Holds an amount only: no users, prompts or answers. */
@Schema({ collection: 'aibudget' })
export class AiBudget {
  /** UTC day, YYYY-MM-DD. */
  @Prop({ type: String, required: true }) _id: string;
  /** Millionths of a US dollar. */
  @Prop({ type: Number, required: true, default: 0 }) micros: number;
}
export const AiBudgetSchema = SchemaFactory.createForClass(AiBudget);

/** USD per million tokens, which is also millionths of a dollar per token. */
interface Price {
  in: number;
  out: number;
}
const OPUS: Price = { in: 4, out: 20 };
const PRICES: Record<string, Price> = { 'claude-opus-5-6': OPUS, 'claude-opus-5-5': OPUS };
/** A fallback model that isn't listed is charged at the highest current price. */
const HIGHEST: Price = { in: 10, out: 50 };

/** Input reserved for an uploaded file (its real size in tokens is known only after the call). */
const FILE_TOKENS = 60_000;
/** Input reserved for the answer schema and message overhead. */
const OVERHEAD_TOKENS = 5_000;

export interface TokenUsage {
  model?: string | null;
  input_tokens?: number | null;
  output_tokens?: number | null;
  cache_creation_input_tokens?: number | null;
  cache_read_input_tokens?: number | null;
}

/** Highest expected cost of a call. One token per character is above what Arabic or English needs. */
export function maxCost(textChars: number, files: number, maxTokens: number): number {
  return (textChars + files * FILE_TOKENS + OVERHEAD_TOKENS) * OPUS.in + maxTokens * OPUS.out;
}

/** Real cost of a finished call, counting every model that ran (a refused request can run two). */
export function actualCost(model: string, usage: TokenUsage & { iterations?: readonly object[] | null }): number {
  const runs = (usage.iterations?.length ? usage.iterations : [usage]) as TokenUsage[];
  return Math.ceil(
    runs.reduce((sum, u) => {
      const price = PRICES[u.model ?? model] ?? HIGHEST;
      const input = (u.input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0) + 2 * (u.cache_creation_input_tokens ?? 0);
      return sum + input * price.in + (u.output_tokens ?? 0) * price.out;
    }, 0),
  );
}

export interface Reservation {
  /** Replaces the reserved amount with the real cost (0 when nothing was billed). */
  settle(cost: number): Promise<void>;
}

/** One daily cap on AI spend, shared by all users. */
@Injectable()
export class AiBudgetService {
  private readonly log = new Logger(AiBudgetService.name);
  private readonly cap: number;

  constructor(
    @InjectModel(AiBudget.name) private readonly budget: Model<AiBudget>,
    config: ConfigService<Env, true>,
  ) {
    this.cap = Math.round(config.get('AI_DAILY_BUDGET_USD', { infer: true }) * 1_000_000);
  }

  /** Sets `cost` aside before a call, so parallel calls can't pass the cap together. Null when it doesn't fit today. */
  async reserve(cost: number, now = new Date()): Promise<Reservation | null> {
    const day = now.toISOString().slice(0, 10);
    if (!(await this.take(day, cost))) {
      this.log.warn(`Daily AI budget reached (${day})`);
      return null;
    }
    return {
      settle: async (actual) => {
        try {
          await this.budget.updateOne({ _id: day }, { $inc: { micros: actual - cost } }).exec();
        } catch {
          // The higher reserved amount stays: the cap still holds.
          this.log.error('Could not record the AI cost');
        }
      },
    };
  }

  private async take(day: string, cost: number): Promise<boolean> {
    if (cost > this.cap) return false; // also stops the upsert from starting a day over the cap
    const filter = { _id: day, micros: { $lte: this.cap - cost } };
    const inc = { $inc: { micros: cost } };
    try {
      await this.budget.updateOne(filter, inc, { upsert: true }).exec();
      return true;
    } catch (err) {
      if ((err as { code?: number }).code !== 11000) throw err;
      // Over the cap, or another call created today's record at the same moment: try once without creating.
      return (await this.budget.updateOne(filter, inc).exec()).matchedCount > 0;
    }
  }
}
