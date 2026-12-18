import { z } from 'zod';
import { addDays } from '../common/day.js';
import { cycleLength, mealsForDay, planDayFor } from '../plans/plan-rules.js';

export interface DayInput {
  date: string;
  logs: { status: string; planMealId?: unknown; items: { calories: number | null }[] }[];
  waterMl: number;
}
export interface PlanInput {
  meals: { _id: { toString(): string }; day?: number | null }[];
  cycleStart?: string | null;
}

export interface WeeklyStats {
  from: string;
  to: string;
  daysWithRecords: number;
  plannedMeals: number;
  eatenPlanned: number;
  skippedPlanned: number;
  extraMeals: number;
  /** Average recorded calories on days with eaten records; null without any. */
  avgCaloriesRecorded: number | null;
  /** Eaten items without a calorie value (the average undercounts them). */
  itemsWithoutCalories: number;
  calorieTarget: number | null;
  waterGoalMl: number | null;
  waterGoalDays: number;
  weightStart: number | null;
  weightEnd: number | null;
}

/** The 7 days ending on [to]. */
export function weekDays(to: string): string[] {
  return Array.from({ length: 7 }, (_, i) => addDays(to, i - 6));
}

/** Deterministic weekly numbers from the user's own records; the AI only puts them into words. */
export function computeWeeklyStats(input: {
  to: string;
  days: DayInput[];
  plan: PlanInput | null;
  planStart: string | null;
  calorieTarget: number | null;
  waterGoalMl: number | null;
  weights: { date: string; kg: number }[];
}): WeeklyStats {
  let planned = 0,
    eatenPlanned = 0,
    skippedPlanned = 0,
    extra = 0,
    missingKcal = 0,
    waterDays = 0;
  const dailyKcal: number[] = [];
  for (const d of input.days) {
    if (input.plan && input.planStart && d.date >= input.planStart) {
      const ids = new Set(
        mealsForDay(input.plan.meals, planDayFor(input.planStart, cycleLength(input.plan.meals), d.date)).map((m) => m._id.toString()),
      );
      planned += ids.size;
      for (const l of d.logs) {
        const id = l.planMealId ? String(l.planMealId) : null;
        if (id && ids.has(id)) {
          if (l.status === 'eaten') eatenPlanned++;
          if (l.status === 'skipped') skippedPlanned++;
        }
      }
    }
    extra += d.logs.filter((l) => !l.planMealId && l.status === 'eaten').length;
    const eaten = d.logs.filter((l) => l.status === 'eaten');
    if (eaten.length > 0) {
      const items = eaten.flatMap((l) => l.items);
      missingKcal += items.filter((i) => i.calories == null).length;
      dailyKcal.push(items.reduce((s, i) => s + (i.calories ?? 0), 0));
    }
    if (input.waterGoalMl != null && d.waterMl >= input.waterGoalMl) waterDays++;
  }
  const w = [...input.weights].sort((a, b) => a.date.localeCompare(b.date));
  return {
    from: input.days[0]?.date ?? input.to,
    to: input.to,
    daysWithRecords: input.days.filter((d) => d.logs.length > 0 || d.waterMl > 0).length,
    plannedMeals: planned,
    eatenPlanned,
    skippedPlanned,
    extraMeals: extra,
    avgCaloriesRecorded: dailyKcal.length ? Math.round(dailyKcal.reduce((a, b) => a + b, 0) / dailyKcal.length) : null,
    itemsWithoutCalories: missingKcal,
    calorieTarget: input.calorieTarget,
    waterGoalMl: input.waterGoalMl,
    waterGoalDays: waterDays,
    weightStart: w[0]?.kg ?? null,
    weightEnd: w.length > 1 ? w[w.length - 1].kg : null,
  };
}

export const InsightSchema = z.object({
  headline: z.string(),
  wins: z.array(z.string()),
  focus: z.array(z.string()),
  tip: z.string().nullable(),
});

export const INSIGHT_SYSTEM = `You write a short weekly progress summary for a user of a nutrition-tracking app, from numbers the app computed from their own records.

Rules:
- Use only the numbers given. Do not invent, estimate or extrapolate other numbers, and do not predict future weight.
- "plannedMeals" counts meals in their dietitian's plan for the days since the plan started; "eatenPlanned" and "skippedPlanned" are what they recorded. Meals they did not record are unknown, not skipped.
- avgCaloriesRecorded covers only days with eaten records and undercounts when itemsWithoutCalories > 0; say so if it matters. calorieTarget is an app estimate, not a prescription.
- Be encouraging and practical, never shaming. No medical advice or diagnosis; for medical questions suggest their dietitian or doctor. Never suggest changing the dietitian's plan.
- headline: one sentence. wins: up to 3 short points. focus: up to 3 short, concrete points for next week. tip: one optional practical tip or null.
- Write in the requested language (for Arabic: simple, friendly Arabic).`;
