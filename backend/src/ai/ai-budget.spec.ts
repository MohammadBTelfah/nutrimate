import { type AddressInfo } from 'node:net';
import { type Server, type ServerResponse, createServer } from 'node:http';
import { ConfigService } from '@nestjs/config';
import { getModelToken } from '@nestjs/mongoose';
import { Test } from '@nestjs/testing';
import { z } from 'zod';
import { AiBudget, AiBudgetService, actualCost, maxCost } from './ai-budget.service.js';
import { DocumentAiService } from './document-ai.service.js';

/** Behaves like the one MongoDB call the service uses, unique _id included. */
class FakeCollection {
  days = new Map<string, number>();
  fail = false;
  updateOne(f: { _id: string; micros?: { $lte: number } }, u: { $inc: { micros: number } }, o?: { upsert?: boolean }) {
    return {
      exec: async () => {
        await Promise.resolve();
        if (this.fail) throw new Error('database down');
        const now = this.days.get(f._id);
        if (now !== undefined && (!f.micros || now <= f.micros.$lte)) {
          this.days.set(f._id, now + u.$inc.micros);
          return { matchedCount: 1 };
        }
        if (!o?.upsert) return { matchedCount: 0 };
        if (now !== undefined) throw Object.assign(new Error('duplicate'), { code: 11000 });
        this.days.set(f._id, u.$inc.micros);
        return { matchedCount: 0 };
      },
    };
  }
  get total() {
    return [...this.days.values()].reduce((a, b) => a + b, 0);
  }
}

async function build(capUsd: number) {
  const db = new FakeCollection();
  const env: Record<string, unknown> = { AI_DAILY_BUDGET_USD: capUsd, ANTHROPIC_API_KEY: 'test-key-not-a-real-one' };
  const m = await Test.createTestingModule({
    providers: [
      DocumentAiService,
      AiBudgetService,
      { provide: getModelToken(AiBudget.name), useValue: db },
      { provide: ConfigService, useValue: { get: (k: string) => env[k] } },
    ],
  }).compile();
  return { db, budget: m.get(AiBudgetService), ai: m.get(DocumentAiService) };
}

describe('AI cost', () => {
  it('uses the published price of the model', () => {
    expect(actualCost('claude-opus-5-5', { input_tokens: 1_000_000, output_tokens: 1_000_000 })).toBe(24_000_000);
  });

  it('adds up every model that ran and charges unknown ones the highest price', () => {
    const iterations = [
      { model: 'claude-opus-5-5', input_tokens: 100, output_tokens: 10 },
      { model: 'some-other-model', input_tokens: 100, output_tokens: 10 },
    ];
    expect(actualCost('some-other-model', { input_tokens: 100, output_tokens: 10, iterations })).toBe(600 + 1500);
  });

  it('fits the largest call the app makes (reading a plan) inside the default cap', () => {
    expect(maxCost(10_000, 1, 32_000)).toBeLessThan(3_000_000);
  });
});

describe('AiBudgetService', () => {
  const day = new Date('2026-12-26T10:00:00Z');

  it('never lets parallel calls pass the cap together', async () => {
    const { budget, db } = await build(1);
    const got = await Promise.all(Array.from({ length: 25 }, () => budget.reserve(100_000, day)));
    expect(got.filter(Boolean)).toHaveLength(10);
    expect(db.total).toBe(1_000_000);
  });

  it('gives back what a call did not use, and starts again the next day', async () => {
    const { budget } = await build(1);
    const first = await budget.reserve(900_000, day);
    expect(await budget.reserve(200_000, day)).toBeNull();
    await first!.settle(50_000);
    expect(await budget.reserve(200_000, day)).not.toBeNull();
    expect(await budget.reserve(1_000_000, new Date('2026-12-27T00:00:00Z'))).not.toBeNull();
  });

  it('a cap of 0 turns the AI off without writing anything', async () => {
    const { budget, db } = await build(0);
    expect(await budget.reserve(1, day)).toBeNull();
    expect(db.days.size).toBe(0);
  });

  it('refuses when the database is down instead of spending uncounted', async () => {
    const { budget, db } = await build(1);
    db.fail = true;
    await expect(budget.reserve(1, day)).rejects.toThrow('database down');
  });
});

describe('DocumentAiService spending (real SDK, local fake API)', () => {
  let server: Server;
  let calls = 0;
  let respond: (res: ServerResponse) => void;

  const event = (type: string, data: object) => `event: ${type}\ndata: ${JSON.stringify({ type, ...data })}\n\n`;
  const start = event('message_start', {
    message: { id: 'm', type: 'message', role: 'assistant', model: 'claude-opus-5-5', content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 1000, output_tokens: 1 } },
  });
  const body = (text: string) =>
    event('content_block_start', { index: 0, content_block: { type: 'text', text: '' } }) +
    event('content_block_delta', { index: 0, delta: { type: 'text_delta', text } }) +
    event('content_block_stop', { index: 0 });
  const end = event('message_delta', { delta: { stop_reason: 'end_turn', stop_sequence: null }, usage: { output_tokens: 200 } }) + event('message_stop', {});
  const stream = (payload: string) => (res: ServerResponse) => {
    res.writeHead(200, { 'content-type': 'text/event-stream' });
    res.end(payload);
  };
  const REAL_COST = 1000 * 4 + 200 * 20;

  beforeAll(async () => {
    server = createServer((req, res) => {
      calls++;
      req.resume().on('end', () => respond(res));
    });
    await new Promise<void>((ok) => server.listen(0, '127.0.0.1', ok));
    vi.stubEnv('ANTHROPIC_BASE_URL', `http://127.0.0.1:${(server.address() as AddressInfo).port}`);
  });
  beforeEach(() => (calls = 0));
  afterAll(async () => {
    vi.unstubAllEnvs();
    await new Promise((ok) => server.close(ok));
  });

  it('records the real cost of a chat reply', async () => {
    const { ai, db } = await build(3);
    respond = stream(start + body('hello') + end);
    expect(await ai.reply('system', [{ role: 'user', content: 'hi' }])).toBe('hello');
    expect(db.total).toBe(REAL_COST);
  });

  it('records a structured answer, and one that was paid for but unreadable', async () => {
    const { ai, db } = await build(3);
    const opts = { system: 's', instruction: 'i', schema: z.object({ a: z.number() }) };
    respond = stream(start + body('{"a":1}') + end);
    expect(await ai.extract(Buffer.from('x'), 'application/pdf', opts)).toEqual({ a: 1 });
    respond = stream(start + body('not json') + end);
    await expect(ai.extract(Buffer.from('x'), 'image/png', opts)).rejects.toThrow();
    expect(db.total).toBe(2 * REAL_COST);
  });

  it('stops before contacting the AI once the cap is reached', async () => {
    const { ai, db } = await build(0.05);
    await expect(ai.reply('system', [{ role: 'user', content: 'hi' }])).rejects.toMatchObject({ code: 'AI_BUDGET_REACHED' });
    expect(calls).toBe(0);
    expect(db.total).toBe(0);
  });

  it('counts nothing for a rejected request, and keeps the full amount when cut off midway', async () => {
    const { ai, db } = await build(3);
    respond = (res) => res.writeHead(400, { 'content-type': 'application/json' }).end('{"type":"error","error":{"type":"invalid_request_error","message":"x"}}');
    await expect(ai.reply('s', [{ role: 'user', content: 'hi' }])).rejects.toMatchObject({ code: 'FILE_UNREADABLE' });
    expect(db.total).toBe(0);
    respond = stream(start + body('half'));
    await expect(ai.reply('s', [{ role: 'user', content: 'hi' }])).rejects.toThrow();
    expect(db.total).toBe(maxCost(3, 0, 4_000));
  });
});
