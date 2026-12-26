import Anthropic from '@anthropic-ai/sdk';
import { betaZodOutputFormat } from '@anthropic-ai/sdk/helpers/beta/zod';
import type { ParsedBetaMessage } from '@anthropic-ai/sdk/lib/beta-parser';
import type { BetaMessageStream } from '@anthropic-ai/sdk/lib/BetaMessageStream';
import { Global, Injectable, Logger, Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { MongooseModule } from '@nestjs/mongoose';
import type { z } from 'zod';
import type { Env } from '../config/env.validation.js';
import type { UploadMimeType } from '../storage/file-signature.js';
import { AiBudget, AiBudgetSchema, AiBudgetService, actualCost, maxCost } from './ai-budget.service.js';

export const DOCUMENT_MODEL = 'claude-opus-5-5';

/** Failure with a stable code the app can localize. Never carries document content. */
export class ExtractionError extends Error {
  constructor(readonly code: string) {
    super(code);
  }
}

export interface ExtractOptions<S extends z.ZodType> {
  system: string;
  instruction: string;
  schema: S;
  /** Defaults to "medium". */
  effort?: 'low' | 'medium' | 'high';
  maxTokens?: number;
}

export interface ChatTurn {
  role: 'user' | 'assistant';
  content: string;
}

/**
 * Reads one uploaded document (PDF or image) with Claude and returns data
 * matching `schema` (structured outputs). Only the file is sent: callers must
 * not add user identity or profile data to the prompt.
 */
@Injectable()
export class DocumentAiService {
  private readonly log = new Logger(DocumentAiService.name);
  private readonly client: Anthropic | null;

  constructor(
    config: ConfigService<Env, true>,
    private readonly budget: AiBudgetService,
  ) {
    const apiKey = config.get('ANTHROPIC_API_KEY', { infer: true });
    this.client = apiKey ? new Anthropic({ apiKey, maxRetries: 2, timeout: 240_000 }) : null;
  }

  get configured() {
    return this.client !== null;
  }

  async extract<S extends z.ZodType>(file: Buffer, mimeType: UploadMimeType, opts: ExtractOptions<S>): Promise<z.infer<S>> {
    const data = file.toString('base64');
    const source: Anthropic.Beta.BetaContentBlockParam =
      mimeType === 'application/pdf'
        ? { type: 'document', source: { type: 'base64', media_type: 'application/pdf', data } }
        : { type: 'image', source: { type: 'base64', media_type: mimeType, data } };
    return this.structured([source, { type: 'text', text: opts.instruction }], opts);
  }

  /** One request whose answer must match `schema` (structured outputs). */
  async structured<S extends z.ZodType>(
    content: Anthropic.Beta.BetaContentBlockParam[],
    opts: ExtractOptions<S>,
  ): Promise<z.infer<S>> {
    if (!this.client) throw new ExtractionError('AI_NOT_CONFIGURED');
    const client = this.client;
    const maxTokens = opts.maxTokens ?? 32_000;
    const text = content.reduce((n, b) => n + (b.type === 'text' ? b.text.length : 0), opts.system.length);
    const files = content.filter((b) => b.type !== 'text').length;
    const message = await this.paid(maxCost(text, files, maxTokens), () =>
      client.beta.messages.stream({
        model: DOCUMENT_MODEL,
        max_tokens: maxTokens,
        betas: ['server-side-fallback-2026-07-01'],
        fallbacks: 'default',
        system: opts.system,
        output_config: { effort: opts.effort ?? 'medium', format: betaZodOutputFormat(opts.schema) },
        messages: [{ role: 'user', content }],
      }),
    );

    if (message.stop_reason === 'refusal') throw new ExtractionError('AI_REFUSED');
    if (message.stop_reason === 'max_tokens') throw new ExtractionError('AI_TRUNCATED');
    const out = message.parsed_output as z.infer<S> | null;
    if (out == null) throw new ExtractionError('AI_INVALID_OUTPUT');
    this.log.log(`extracted model=${message.model} in=${message.usage.input_tokens} out=${message.usage.output_tokens}`);
    return out;
  }

  /** A plain-text reply to a conversation (the assistant). */
  async reply(system: string, turns: ChatTurn[], maxTokens = 4_000): Promise<string> {
    if (!this.client) throw new ExtractionError('AI_NOT_CONFIGURED');
    const client = this.client;
    const text = turns.reduce((n, t) => n + t.content.length, system.length);
    const message = await this.paid(maxCost(text, 0, maxTokens), () =>
      client.beta.messages.stream({
        model: DOCUMENT_MODEL,
        max_tokens: maxTokens,
        betas: ['server-side-fallback-2026-07-01'],
        fallbacks: 'default',
        system,
        output_config: { effort: 'low' },
        messages: turns.map((t) => ({ role: t.role, content: t.content })),
      }),
    );
    if (message.stop_reason === 'refusal') throw new ExtractionError('AI_REFUSED');
    const answer = message.content
      .filter((b): b is Anthropic.Beta.BetaTextBlock => b.type === 'text')
      .map((b) => b.text)
      .join('\n')
      .trim();
    if (!answer) throw new ExtractionError('AI_INVALID_OUTPUT');
    this.log.log(`reply model=${message.model} in=${message.usage.input_tokens} out=${message.usage.output_tokens}`);
    return answer;
  }

  /** Every paid request goes through here: its highest cost is set aside first, then corrected to the real one. */
  private async paid<T>(cost: number, start: () => BetaMessageStream<T>): Promise<ParsedBetaMessage<T>> {
    const reservation = await this.budget.reserve(cost);
    if (!reservation) throw new ExtractionError('AI_BUDGET_REACHED');
    let seen: Anthropic.Beta.BetaMessage | undefined;
    try {
      const stream = start();
      stream.on('streamEvent', (_event, snapshot) => (seen = snapshot));
      const message = await stream.finalMessage();
      await reservation.settle(actualCost(message.model, message.usage));
      return message;
    } catch (err) {
      // No answer started: nothing billed. Cut off midway: the real cost is unknown, so the reserved amount stays.
      if (!seen) await reservation.settle(0);
      else if (seen.stop_reason) await reservation.settle(actualCost(seen.model, seen.usage));
      throw new ExtractionError(this.errorCode(err));
    }
  }

  private errorCode(err: unknown): string {
    if (err instanceof Anthropic.AuthenticationError || err instanceof Anthropic.PermissionDeniedError) {
      this.log.error('Anthropic credentials rejected');
      return 'AI_NOT_CONFIGURED';
    }
    if (err instanceof Anthropic.RateLimitError) return 'AI_BUSY';
    if (err instanceof Anthropic.BadRequestError) {
      // e.g. unreadable/encrypted PDF, too many pages, or no credit. Log status only.
      this.log.warn(`Anthropic rejected the request (status ${err.status})`);
      return 'FILE_UNREADABLE';
    }
    if (err instanceof Anthropic.APIError) {
      this.log.error(`Anthropic API error status=${err.status}`);
      return 'AI_UNAVAILABLE';
    }
    this.log.error('Extraction failed (connection or parse error)');
    return 'AI_UNAVAILABLE';
  }
}

@Global()
@Module({
  imports: [MongooseModule.forFeature([{ name: AiBudget.name, schema: AiBudgetSchema }])],
  providers: [DocumentAiService, AiBudgetService],
  exports: [DocumentAiService],
})
export class AiModule {}
