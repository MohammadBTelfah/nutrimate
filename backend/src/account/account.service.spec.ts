import { UnauthorizedException } from '@nestjs/common';
import { Schema, Types } from 'mongoose';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { FoodSchema } from '../foods/food.schema.js';
import { MealLogSchema } from '../meal-logs/meal-log.schema.js';
import { UsersService } from '../users/users.service.js';
import { AccountService } from './account.service.js';

const deleteUser = vi.hoisted(() => vi.fn());
vi.mock('@supabase/supabase-js', () => ({ createClient: () => ({ auth: { admin: { deleteUser } } }) }));

const user = { _id: new Types.ObjectId(), supabaseId: 'sb-1' };
const auth = { id: 'sb-1', email: 'a@example.com' };

function setup(key: string | undefined = 'k') {
  const steps: string[] = [];
  const done = <T>(v?: T) => ({ exec: async () => v });
  const model = (name: string, schema: Schema) => ({
    schema,
    deleteMany: vi.fn((filter: object) => {
      steps.push(`${name} ${Object.keys(filter).join()}`);
      return done();
    }),
  });
  const models = { MealLog: model('MealLog', MealLogSchema), Food: model('Food', FoodSchema), Budget: model('Budget', new Schema({ micros: Number })) };
  const users = {
    updateOne: vi.fn((_: object, change: object) => {
      steps.push(JSON.stringify(Object.entries(change).map(([op, v]) => [op, Object.keys(v as object).join()])));
      return done();
    }),
    find: () => ({ limit: () => done([]) }),
  };
  const usersService = { resolve: vi.fn(async () => user), forget: vi.fn() };
  const storage = { removeFolder: vi.fn(async (f: string) => void steps.push(f)) };
  deleteUser.mockImplementation(async () => (steps.push('sign-in'), { error: null }));
  const svc = new AccountService({ models } as never, users as never, usersService as never, storage as never, { get: () => key } as never);
  return { svc, steps, models, storage, usersService };
}

describe('AccountService.remove', () => {
  beforeEach(() => vi.clearAllMocks());

  it('locks the account, then removes files, own records, the sign-in and the email', async () => {
    const { svc, steps, models, usersService } = setup();
    await svc.remove(auth);
    const id = user._id.toString();
    expect(steps).toEqual([
      '[["$set","deletedAt"]]',
      `plans/${id}`,
      `body-reports/${id}`,
      `progress-photos/${id}`,
      'MealLog user',
      'Food owner',
      'sign-in',
      '[["$unset","email"]]',
    ]);
    expect(models.MealLog.deleteMany).toHaveBeenCalledWith({ user: user._id });
    expect(models.Food.deleteMany).toHaveBeenCalledWith({ owner: user._id });
    expect(deleteUser).toHaveBeenCalledWith('sb-1');
    expect(usersService.forget).toHaveBeenCalledWith('sb-1');
  });

  it('a file that cannot be removed keeps the sign-in and unlocks the account', async () => {
    const { svc, steps, storage } = setup();
    storage.removeFolder.mockRejectedValueOnce(new Error('down'));
    await expect(svc.remove(auth)).rejects.toMatchObject({ response: { code: 'ACCOUNT_DELETE_FAILED' } });
    expect(deleteUser).not.toHaveBeenCalled();
    expect(steps).toEqual(['[["$set","deletedAt"]]', '[["$unset","deletedAt"]]']);
  });

  it('a sign-in that is already gone counts as deleted; other errors do not', async () => {
    const { svc } = setup();
    deleteUser.mockResolvedValueOnce({ error: { code: 'user_not_found' } });
    await expect(svc.remove(auth)).resolves.toBeUndefined();
    deleteUser.mockResolvedValueOnce({ error: { code: 'unexpected_failure' } });
    await expect(svc.remove(auth)).rejects.toMatchObject({ status: 503 });
  });
});

describe('a deleted account', () => {
  it('is refused, not created again, for a token issued before the deletion', async () => {
    const taken = { orFail: () => ({ exec: () => Promise.reject(Object.assign(new Error('dup'), { code: 11000 })) }) };
    const svc = new UsersService({ findOneAndUpdate: () => taken } as never);
    await expect(svc.resolve(auth)).rejects.toBeInstanceOf(UnauthorizedException);
  });
});
