import { BadRequestException, HttpException, HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { cleanText } from '../common/sanitize.js';
import { InjectModel } from '@nestjs/mongoose';
import { type Model, Types } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { assertDay } from '../common/day.js';
import { FoodsService, type ResolvedItem } from '../foods/foods.service.js';
import { sumNutrients } from '../nutrition/nutrition.js';
import { mealNutrients } from '../plans/plan-rules.js';
import { NutritionPlan } from '../plans/plan.schema.js';
import { UsersService } from '../users/users.service.js';
import type { MealLogDto } from './dto/meal-log.dto.js';
import { MealLog, type MealLogDocument } from './meal-log.schema.js';

export const MAX_LOGS_PER_DAY = 30;

@Injectable()
export class MealLogsService {
  constructor(
    @InjectModel(MealLog.name) private readonly logs: Model<MealLog>,
    @InjectModel(NutritionPlan.name) private readonly plans: Model<NutritionPlan>,
    private readonly foods: FoodsService,
    private readonly users: UsersService,
  ) {}

  /** The day's records and totals of what was eaten (never planned values unless recorded). */
  async day(auth: AuthUser, date: unknown) {
    const day = assertDay(date);
    const user = await this.users.resolve(auth);
    const docs = await this.logs.find({ user: user._id, date: day }).sort({ time: 1, createdAt: 1 }).exec();
    return { date: day, logs: docs.map((d) => this.toResponse(d)), consumed: consumedTotals(docs) };
  }

  /** Create a record; for a planned meal, replaces that day's record for it. */
  async save(auth: AuthUser, dto: MealLogDto) {
    const day = assertDay(dto.date);
    const user = await this.users.resolve(auth);
    const data = await this.build(user._id, dto);
    if (dto.planMealId) {
      const doc = await this.logs
        .findOneAndUpdate(
          { user: user._id, date: day, planMealId: new Types.ObjectId(dto.planMealId) },
          {
            $set: { status: data.status, name: data.name, time: data.time, items: data.items, notes: data.notes, choices: data.choices },
            $setOnInsert: { planId: data.planId },
          },
          { upsert: true, new: true, runValidators: true },
        )
        .orFail()
        .exec();
      return this.toResponse(doc);
    }
    if ((await this.logs.countDocuments({ user: user._id, date: day }).exec()) >= MAX_LOGS_PER_DAY) {
      throw new HttpException({ code: 'LOG_LIMIT', limit: MAX_LOGS_PER_DAY }, HttpStatus.TOO_MANY_REQUESTS);
    }
    return this.toResponse(await this.logs.create({ user: user._id, date: day, ...data }));
  }

  async update(auth: AuthUser, id: string, dto: MealLogDto) {
    const user = await this.users.resolve(auth);
    const doc = await this.owned(user._id, id);
    if (dto.date !== doc.date || (dto.planMealId ?? null) !== (doc.planMealId?.toString() ?? null)) {
      throw new BadRequestException({ code: 'LOG_IDENTITY_IMMUTABLE' });
    }
    const data = await this.build(user._id, dto);
    doc.set({ status: data.status, name: data.name, time: data.time, items: data.items, notes: data.notes, choices: data.choices });
    await doc.save();
    return this.toResponse(doc);
  }

  async remove(auth: AuthUser, id: string) {
    const user = await this.users.resolve(auth);
    await (await this.owned(user._id, id)).deleteOne();
  }

  private async build(userId: Types.ObjectId, dto: MealLogDto) {
    let items: ResolvedItem[] = [];
    let planId: Types.ObjectId | undefined;
    if (dto.planMealId) {
      const plan = await this.plans
        .findOne({ user: userId, isActive: true, 'meals._id': new Types.ObjectId(dto.planMealId) })
        .exec();
      if (!plan) throw new NotFoundException({ code: 'PLAN_MEAL_NOT_FOUND' });
      planId = plan._id;
      const meal = plan.meals.find((m) => m._id.toString() === dto.planMealId)!;
      if (dto.status === 'eaten' && dto.asPlanned) {
        const { estimated, ...values } = mealNutrients(meal);
        items = [{ name: meal.name, ...values, basis: estimated ? 'estimate' : 'plan' }];
      }
    } else if (dto.asPlanned) {
      throw new BadRequestException({ code: 'PLAN_MEAL_REQUIRED' });
    }
    if (dto.status === 'eaten' && !dto.asPlanned) items = await this.foods.resolveItems(userId, dto.items ?? []);
    if (dto.status === 'eaten' && items.length === 0) throw new BadRequestException({ code: 'ITEMS_REQUIRED' });
    const choices = dto.status === 'eaten' && dto.asPlanned
      ? (dto.choices ?? []).map((c) => cleanText(c, 120)).filter((c): c is string => !!c)
      : [];
    return { status: dto.status, name: dto.name, time: dto.time, notes: dto.notes, items, planId, choices: choices.length ? choices : undefined };
  }

  private async owned(userId: Types.ObjectId, id: string): Promise<MealLogDocument> {
    if (!Types.ObjectId.isValid(id)) throw new NotFoundException({ code: 'LOG_NOT_FOUND' });
    const doc = await this.logs.findOne({ _id: id, user: userId }).exec();
    if (!doc) throw new NotFoundException({ code: 'LOG_NOT_FOUND' });
    return doc;
  }

  private toResponse(d: MealLogDocument) {
    return {
      id: d._id.toString(),
      date: d.date,
      status: d.status,
      planMealId: d.planMealId?.toString() ?? null,
      name: d.name,
      time: d.time ?? null,
      notes: d.notes ?? null,
      choices: d.choices ?? [],
      items: d.items.map((i) => ({
        foodId: i.foodId?.toString() ?? null,
        name: i.name,
        amount: i.amount ?? null,
        unit: i.unit ?? null,
        calories: i.calories,
        proteinG: i.proteinG,
        carbsG: i.carbsG,
        fatG: i.fatG,
        basis: i.basis,
      })),
      totals: sumNutrients(d.items),
    };
  }
}

/** Only meals the user confirmed eating count; "later" has no details yet. */
export function consumedTotals(logs: Pick<MealLog, 'status' | 'items'>[]) {
  return sumNutrients(logs.filter((l) => l.status === 'eaten').flatMap((l) => l.items));
}
