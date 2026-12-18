import { HttpException, HttpStatus, Injectable, Logger, NotFoundException, type OnModuleInit } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { type Basis, type Nutrients, scaleNutrients } from '../nutrition/nutrition.js';
import { matchKey } from '../plans/plan-rules.js';
import { UsersService } from '../users/users.service.js';
import type { CreateFoodDto, FoodItemDto, SavedMealDto } from './dto/food.dto.js';
import { Food, type FoodDocument, SavedMeal } from './food.schema.js';
import { SEED_FOODS } from './foods.seed.js';

export const MAX_CUSTOM_FOODS = 500;
export const MAX_SAVED_MEALS = 100;
const SEARCH_LIMIT = 30;

export interface ResolvedItem extends Nutrients {
  foodId?: Types.ObjectId;
  name: string;
  amount?: number;
  unit?: string;
  basis: Basis;
}

const escapeRegex = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const searchTextOf = (en: string, ar: string) => `${matchKey(en)} ${matchKey(ar)}`;

@Injectable()
export class FoodsService implements OnModuleInit {
  private readonly log = new Logger(FoodsService.name);

  constructor(
    @InjectModel(Food.name) private readonly foods: Model<Food>,
    @InjectModel(SavedMeal.name) private readonly saved: Model<SavedMeal>,
    private readonly users: UsersService,
  ) {}

  /** Upsert the starter entries (idempotent; keyed by seedId). */
  async onModuleInit() {
    try {
      await this.foods.bulkWrite(
        SEED_FOODS.map((f) => ({
          updateOne: {
            filter: { seedId: f.seedId },
            update: { $set: { ...f, owner: null, verified: false, searchText: searchTextOf(f.nameEn, f.nameAr) } },
            upsert: true,
          },
        })),
      );
    } catch {
      this.log.warn('Could not seed the food database');
    }
  }

  /** Shared foods plus the user's own, matched on Arabic or English names. */
  async search(auth: AuthUser, q: string | undefined) {
    const user = await this.users.resolve(auth);
    const key = matchKey(String(q ?? '').slice(0, 60));
    const filter: Record<string, unknown> = { $or: [{ owner: null }, { owner: user._id }] };
    if (key) filter.searchText = { $regex: escapeRegex(key) };
    const docs = await this.foods.find(filter).sort({ owner: -1, nameEn: 1 }).limit(SEARCH_LIMIT).exec();
    return docs.map((d) => this.toFood(d));
  }

  async createCustom(auth: AuthUser, dto: CreateFoodDto) {
    const user = await this.users.resolve(auth);
    if ((await this.foods.countDocuments({ owner: user._id }).exec()) >= MAX_CUSTOM_FOODS) {
      throw new HttpException({ code: 'FOOD_LIMIT', limit: MAX_CUSTOM_FOODS }, HttpStatus.TOO_MANY_REQUESTS);
    }
    const doc = await this.foods.create({
      owner: user._id,
      nameEn: dto.name,
      nameAr: dto.name,
      servingAmount: dto.servingAmount,
      servingUnit: dto.servingUnit,
      calories: dto.calories ?? null,
      proteinG: dto.proteinG ?? null,
      carbsG: dto.carbsG ?? null,
      fatG: dto.fatG ?? null,
      source: dto.source ?? 'USER_ENTERED',
      verified: false,
      searchText: searchTextOf(dto.name, ''),
    });
    return this.toFood(doc);
  }

  async deleteCustom(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'FOOD_NOT_FOUND' });
    const res = await this.foods.deleteOne({ _id: id, owner: user._id }).exec();
    if (res.deletedCount === 0) throw new NotFoundException({ code: 'FOOD_NOT_FOUND' });
  }

  /**
   * Turn submitted items into stored items. With a foodId the server computes
   * the values from the food record (client numbers are ignored); without one
   * the user's own numbers are kept as "user".
   */
  async resolveItems(userId: Types.ObjectId, items: FoodItemDto[]): Promise<ResolvedItem[]> {
    const ids = [...new Set(items.filter((i) => i.foodId).map((i) => i.foodId!))];
    const docs = ids.length
      ? await this.foods.find({ _id: { $in: ids }, $or: [{ owner: null }, { owner: userId }] }).exec()
      : [];
    const byId = new Map(docs.map((d) => [d._id.toString(), d]));
    return items.map((i) => {
      if (!i.foodId) {
        return {
          name: i.name,
          amount: i.amount,
          unit: i.unit,
          calories: i.calories ?? null,
          proteinG: i.proteinG ?? null,
          carbsG: i.carbsG ?? null,
          fatG: i.fatG ?? null,
          basis: i.basis ?? 'user',
        };
      }
      const f = byId.get(i.foodId);
      if (!f) throw new NotFoundException({ code: 'FOOD_NOT_FOUND' });
      if (i.amount == null || i.amount <= 0) throw new HttpException({ code: 'AMOUNT_REQUIRED' }, HttpStatus.BAD_REQUEST);
      return {
        foodId: f._id,
        name: i.name,
        amount: i.amount,
        unit: f.servingUnit,
        ...scaleNutrients(f, f.servingAmount, i.amount),
        basis: f.owner ? 'custom' : f.verified ? 'verified' : 'database',
      };
    });
  }

  async listSaved(auth: AuthUser) {
    const user = await this.users.resolve(auth);
    const docs = await this.saved.find({ user: user._id }).sort({ name: 1 }).limit(MAX_SAVED_MEALS).lean().exec();
    return docs.map((d) => ({ id: d._id.toString(), name: d.name, items: d.items.map((i) => this.toItem(i)) }));
  }

  async createSaved(auth: AuthUser, dto: SavedMealDto) {
    const user = await this.users.resolve(auth);
    if ((await this.saved.countDocuments({ user: user._id }).exec()) >= MAX_SAVED_MEALS) {
      throw new HttpException({ code: 'SAVED_MEAL_LIMIT', limit: MAX_SAVED_MEALS }, HttpStatus.TOO_MANY_REQUESTS);
    }
    const items = await this.resolveItems(user._id, dto.items);
    const doc = await this.saved.create({ user: user._id, name: dto.name, items });
    return { id: doc._id.toString(), name: doc.name, items: doc.items.map((i) => this.toItem(i)) };
  }

  async deleteSaved(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'SAVED_MEAL_NOT_FOUND' });
    const res = await this.saved.deleteOne({ _id: id, user: user._id }).exec();
    if (res.deletedCount === 0) throw new NotFoundException({ code: 'SAVED_MEAL_NOT_FOUND' });
  }

  private toItem(i: { foodId?: Types.ObjectId; name: string; amount?: number; unit?: string } & Partial<Nutrients>) {
    return {
      foodId: i.foodId?.toString() ?? null,
      name: i.name,
      amount: i.amount ?? null,
      unit: i.unit ?? null,
      calories: i.calories ?? null,
      proteinG: i.proteinG ?? null,
      carbsG: i.carbsG ?? null,
      fatG: i.fatG ?? null,
    };
  }

  private toFood(d: FoodDocument) {
    return {
      id: d._id.toString(),
      nameEn: d.nameEn,
      nameAr: d.nameAr,
      servingAmount: d.servingAmount,
      servingUnit: d.servingUnit,
      calories: d.calories,
      proteinG: d.proteinG,
      carbsG: d.carbsG,
      fatG: d.fatG,
      source: d.source,
      verified: d.verified,
      custom: d.owner !== null,
    };
  }
}
