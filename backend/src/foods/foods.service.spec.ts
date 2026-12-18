import { Types } from 'mongoose';
import { FoodsService } from './foods.service.js';

const userId = new Types.ObjectId();
const exec = <T>(v: T) => ({ exec: vi.fn().mockResolvedValue(v) });
const rice = {
  _id: new Types.ObjectId(),
  owner: null,
  verified: false,
  servingAmount: 100,
  servingUnit: 'g',
  calories: 130,
  proteinG: 2.7,
  carbsG: 28.2,
  fatG: 0.3,
};
const mine = { ...rice, _id: new Types.ObjectId(), owner: userId, calories: null };

function setup(found: unknown[] = [rice, mine]) {
  const foods = {
    find: vi.fn((_q: Record<string, any>) => ({ ...exec(found), sort: () => ({ limit: () => exec(found) }) })),
    countDocuments: vi.fn(() => exec(0)),
  };
  const service = new FoodsService(foods as never, {} as never, { resolve: vi.fn().mockResolvedValue({ _id: userId }) } as never);
  return { service, foods };
}

describe('FoodsService.resolveItems', () => {
  it('computes values from the food record and ignores client numbers', async () => {
    const { service } = setup();
    const [item] = await service.resolveItems(userId, [
      { foodId: rice._id.toString(), name: 'Rice', amount: 150, calories: 9999 },
    ]);
    expect(item).toMatchObject({ calories: 195, proteinG: 4.1, unit: 'g', basis: 'database' });
  });

  it('marks custom foods, keeps unknown values unknown, and keeps typed items as "user"', async () => {
    const { service } = setup();
    const [a, b] = await service.resolveItems(userId, [
      { foodId: mine._id.toString(), name: 'Mine', amount: 50 },
      { name: 'Street sandwich', calories: 450 },
    ]);
    expect(a).toMatchObject({ basis: 'custom', calories: null, proteinG: 1.4 });
    expect(b).toMatchObject({ basis: 'user', calories: 450, proteinG: null });
  });

  it('only finds shared foods or the user\'s own', async () => {
    const { service, foods } = setup([]);
    await expect(service.resolveItems(userId, [{ foodId: rice._id.toString(), name: 'x', amount: 1 }])).rejects.toMatchObject({
      status: 404,
    });
    expect(foods.find.mock.calls[0][0]).toMatchObject({ $or: [{ owner: null }, { owner: userId }] });
  });

  it('needs an amount with a food', async () => {
    const { service } = setup();
    await expect(service.resolveItems(userId, [{ foodId: rice._id.toString(), name: 'x' }])).rejects.toMatchObject({ status: 400 });
  });

  it('search escapes regex characters and normalizes Arabic', async () => {
    const { service, foods } = setup();
    await service.search({ id: 'sb' }, 'الأرز (.*)');
    expect(foods.find.mock.calls[0][0].searchText).toEqual({ $regex: 'ارز \\(\\.\\*\\)' });
  });
});
