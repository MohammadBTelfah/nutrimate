import { BadRequestException, Injectable } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import type { Model } from 'mongoose';
import type { AuthUser } from '../auth/supabase-jwt.verifier.js';
import { BodyReport } from '../body-reports/body-report.schema.js';
import { addDays, assertDay } from '../common/day.js';
import { adherenceDay, streak, type AdherenceDay } from './adherence.js';
import { HHMM } from '../common/sanitize.js';
import { MealLog } from '../meal-logs/meal-log.schema.js';
import { HealthMeasurement } from '../measurements/measurement.schema.js';
import { consumedTotals } from '../meal-logs/meal-logs.service.js';
import { remaining, sumNutrients } from '../nutrition/nutrition.js';
import { cycleLength, mealsForDay, planDayFor, mealNutrients } from '../plans/plan-rules.js';
import { NutritionPlan } from '../plans/plan.schema.js';
import { computeEstimates } from '../profiles/health-calculations.js';
import { HealthProfile } from '../profiles/health-profile.schema.js';
import { UsersService } from '../users/users.service.js';
import { WaterService } from '../water/water.service.js';

/**
 * Everything on the home screen, from the user's own records only. Planned,
 * consumed and target values are reported separately and never mixed.
 */
@Injectable()
export class DashboardService {
  constructor(
    @InjectModel(HealthProfile.name) private readonly profiles: Model<HealthProfile>,
    @InjectModel(NutritionPlan.name) private readonly plans: Model<NutritionPlan>,
    @InjectModel(MealLog.name) private readonly logs: Model<MealLog>,
    @InjectModel(BodyReport.name) private readonly reports: Model<BodyReport>,
    @InjectModel(HealthMeasurement.name) private readonly entries: Model<HealthMeasurement>,
    private readonly water: WaterService,
    private readonly users: UsersService,
  ) {}

  /** `time` = the user's local "HH:mm", used to pick the upcoming meal. */
  async get(auth: AuthUser, date: unknown, time: unknown) {
    const day = assertDay(date);
    if (time !== undefined && (typeof time !== 'string' || !HHMM.test(time))) {
      throw new BadRequestException({ code: 'INVALID_TIME' });
    }
    const user = await this.users.resolve(auth);
    const [profile, plan, logs, body, water, lastWeight] = await Promise.all([
      this.profiles.findOne({ user: user._id }).lean().exec(),
      this.plans.findOne({ user: user._id, isActive: true }).lean().exec(),
      this.logs.find({ user: user._id, date: day }).lean().exec(),
      this.reports
        .findOne({ user: user._id, status: 'confirmed' })
        .sort({ visitDate: -1, createdAt: -1 })
        .lean()
        .exec(),
      this.water.dayFor(user._id, day),
      this.entries.findOne({ user: user._id, type: 'weight' }).sort({ date: -1, createdAt: -1 }).lean().exec(),
    ]);

    const estimates = profile ? computeEstimates(profile) : null;
    const consumed = consumedTotals(logs);
    const metric = (k: string) => body?.measurements.find((m) => m.key === k)?.value ?? null;
    const bodyWeight = metric('weight');
    const bodyDay = body?.visitDate?.toISOString().slice(0, 10) ?? null;
    // Newest recorded weight wins (a manual entry on the same day as a report wins).
    const useEntry = lastWeight != null && (bodyWeight == null || bodyDay == null || lastWeight.date >= bodyDay);
    const recorded = useEntry
      ? { value: lastWeight.value, source: 'measurement', date: lastWeight.date }
      : bodyWeight != null
        ? { value: bodyWeight, source: 'body-report', date: bodyDay }
        : null;

    // Multi-day plans: only the meals of the plan's day on [day].
    const planMeals = plan
      ? mealsForDay(
          plan.meals,
          planDayFor(plan.cycleStart ?? (plan.confirmedAt ?? plan.createdAt)?.toISOString().slice(0, 10) ?? day, cycleLength(plan.meals), day),
        )
      : [];
    const logByMeal = new Map(logs.filter((l) => l.planMealId).map((l) => [l.planMealId!.toString(), l.status]));
    const meals = planMeals
      .map((m) => ({ id: m._id.toString(), name: m.name, time: m.scheduledTime ?? m.time ?? null, m }))
      .sort((a, b) => (a.time ?? '99:99').localeCompare(b.time ?? '99:99'));
    const upcoming = meals.find((m) => !logByMeal.has(m.id) && m.time != null && (time === undefined || m.time >= time));

    // The active plan's day sets the target when it gives calories (written total, else its meals);
    // otherwise the profile estimate does.
    const plannedValues = planMeals.map(mealNutrients);
    const plannedTotals = sumNutrients(plannedValues);
    const written = plan?.dailyTotals;
    const planKcal = written?.calories ?? (plannedTotals.calories > 0 ? plannedTotals.calories : null);
    const macro = (k: 'proteinG' | 'carbsG' | 'fatG') =>
      written?.[k] ?? (plannedTotals[k] > 0 ? plannedTotals[k] : (estimates?.macros[k] ?? null));
    const targets =
      planKcal != null
        ? {
            calories: planKcal,
            proteinG: macro('proteinG'),
            carbsG: macro('carbsG'),
            fatG: macro('fatG'),
            isEstimate: written?.calories == null && plannedValues.some((v) => v.estimated),
            source: 'plan' as const,
          }
        : estimates
          ? {
              calories: estimates.calorieTargetKcal,
              proteinG: estimates.macros.proteinG,
              carbsG: estimates.macros.carbsG,
              fatG: estimates.macros.fatG,
              isEstimate: true,
              source: 'profile' as const,
            }
          : null;

    return {
      date: day,
      weight: {
        currentKg: recorded?.value ?? profile?.weightKg ?? null,
        source: recorded?.source ?? (profile ? 'profile' : null),
        date: recorded?.date ?? null,
        targetKg: profile?.targetWeightKg ?? null,
      },
      targets,
      planned: plan
        ? { ...plannedTotals, dailyTotalWritten: written?.calories ?? null, estimated: plannedValues.some((v) => v.estimated) }
        : null,
      consumed,
      remainingCalories: remaining(targets?.calories, consumed.calories),
      water: { totalMl: water.totalMl, goalMl: water.goalMl },
      meals: {
        planned: meals.length,
        eaten: logs.filter((l) => l.status === 'eaten').length,
        eatenPlanned: meals.filter((m) => logByMeal.get(m.id) === 'eaten').length,
        skipped: logs.filter((l) => l.status === 'skipped').length,
        later: logs.filter((l) => l.status === 'later').length,
      },
      upcomingMeal: upcoming ? { id: upcoming.id, name: upcoming.name, time: upcoming.time } : null,
      latestBody: body
        ? {
            id: body._id.toString(),
            visitDate: body.visitDate?.toISOString().slice(0, 10) ?? null,
            weight: bodyWeight,
            bodyFatPercent: metric('bodyFatPercent'),
            skeletalMuscleMass: metric('skeletalMuscleMass'),
          }
        : null,
    };
  }

  /** Last 7 days of plan adherence (ending [date]) and the current on-plan streak (up to 60 days back). */
  async adherence(auth: AuthUser, date: unknown) {
    const today = assertDay(date);
    const user = await this.users.resolve(auth);
    const from = addDays(today, -59);
    const [plan, logs] = await Promise.all([
      this.plans.findOne({ user: user._id, isActive: true }).lean().exec(),
      this.logs
        .find({ user: user._id, date: { $gte: from, $lte: today }, status: 'eaten', planMealId: { $ne: null } })
        .select('date planMealId')
        .lean()
        .exec(),
    ]);
    const eatenByDay = new Map<string, Set<string>>();
    for (const l of logs) {
      if (!eatenByDay.has(l.date)) eatenByDay.set(l.date, new Set());
      eatenByDay.get(l.date)!.add(l.planMealId!.toString());
    }
    const days = new Map<string, AdherenceDay>();
    if (plan) {
      const start = plan.cycleStart ?? (plan.confirmedAt ?? plan.createdAt)?.toISOString().slice(0, 10) ?? today;
      const len = cycleLength(plan.meals);
      for (let d = from; d <= today; d = addDays(d, 1)) {
        if (d < start) continue;
        // Count real meals only (skip empty markers such as a water reminder).
        const meals = mealsForDay(plan.meals, planDayFor(start, len, d)).filter(
          (m) => (m.items?.length ?? 0) > 0 || (m.calories ?? 0) > 0,
        );
        const eaten = eatenByDay.get(d);
        days.set(d, adherenceDay(d, meals.length, meals.filter((m) => eaten?.has(m._id.toString())).length));
      }
    }
    const week = Array.from({ length: 7 }, (_, i) => addDays(today, i - 6)).map((d) => days.get(d) ?? adherenceDay(d, 0, 0));
    const counted = week.filter((d) => d.ratio != null);
    return {
      days: week,
      onPlanDays: counted.filter((d) => d.onPlan).length,
      countedDays: counted.length,
      percent: counted.length ? Math.round((counted.reduce((s, d) => s + d.ratio!, 0) / counted.length) * 100) : null,
      streak: streak(today, days),
    };
  }
}
