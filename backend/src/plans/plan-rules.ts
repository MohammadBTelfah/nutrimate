import { HHMM, cleanText } from '../common/sanitize.js';
import type { Extraction } from './extraction.schema.js';

export interface ItemData {
  name: string;
  quantity?: number;
  unit?: string;
  notes?: string;
}
export interface MealData {
  name: string;
  day?: number;
  time?: string;
  scheduledTime?: string;
  items: ItemData[];
  instructions?: string;
  calories?: number;
  proteinG?: number;
  carbsG?: number;
  fatG?: number;
}
export interface TotalsData {
  calories?: number;
  proteinG?: number;
  carbsG?: number;
  fatG?: number;
}
export interface IssueData {
  code: string;
  mealIndex?: number;
  itemIndex?: number;
  detail?: string;
}

/** A weekly plan with 5–6 meals a day fits. */
export const MAX_MEALS = 60;
export const MAX_DAYS = 7;

/** Number of days a plan repeats over (1 when no meal has a day). */
export function cycleLength(meals: { day?: number | null }[]): number {
  return Math.max(1, ...meals.map((m) => m.day ?? 1));
}

/** 1-based day of the plan on [date], counting [start] as day 1 and repeating every [length] days. */
export function planDayFor(start: string, length: number, date: string): number {
  if (length <= 1) return 1;
  const diff = Math.round((Date.parse(`${date}T00:00:00Z`) - Date.parse(`${start}T00:00:00Z`)) / 86_400_000);
  return (((diff % length) + length) % length) + 1;
}

/** Meals eaten on [day]: that day's meals plus the ones without a day. */
export function mealsForDay<T extends { day?: number | null }>(meals: T[], day: number): T[] {
  return meals.filter((m) => m.day == null || m.day === day);
}
export const MAX_ITEMS = 40;

const num = (v: number | null | undefined, max: number) =>
  typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= max
    ? Math.round(v * 100) / 100
    : undefined;

function totals(t: Extraction['dailyTotals']): TotalsData | undefined {
  if (!t) return undefined;
  const out = {
    calories: num(t.calories, 20_000),
    proteinG: num(t.proteinG, 2_000),
    carbsG: num(t.carbsG, 4_000),
    fatG: num(t.fatG, 2_000),
  };
  return Object.values(out).some((v) => v !== undefined) ? out : undefined;
}

/**
 * Bound and sanitize model output before it is stored. Values that fall
 * outside sane ranges become empty (for the user to fill in) rather than
 * being guessed or clamped.
 */
export function normalizeExtraction(ex: Extraction) {
  const warnings = ex.warnings.map((w) => cleanText(w, 300)).filter((w): w is string => !!w);
  if (ex.meals.length > MAX_MEALS) warnings.push(`MEALS_TRUNCATED:${MAX_MEALS}`);

  const meals: MealData[] = ex.meals.slice(0, MAX_MEALS).map((m, i) => {
    const time = m.time && HHMM.test(m.time.trim()) ? m.time.trim() : undefined;
    if (m.items.length > MAX_ITEMS) warnings.push(`ITEMS_TRUNCATED:${i}`);
    const day = Number.isInteger(m.day) && m.day! >= 1 && m.day! <= MAX_DAYS ? m.day! : undefined;
    return {
      name: cleanText(m.name, 120) ?? `#${i + 1}`,
      day,
      time,
      items: m.items
        .slice(0, MAX_ITEMS)
        .map((it) => ({
          name: cleanText(it.name, 200) ?? '',
          quantity: num(it.quantity, 100_000),
          unit: cleanText(it.unit, 40),
          notes: cleanText(it.notes, 500),
        }))
        .filter((it) => it.name.length > 0),
      instructions: cleanText(m.instructions, 1000),
      calories: num(m.calories, 10_000),
      proteinG: num(m.proteinG, 1_000),
      carbsG: num(m.carbsG, 2_000),
      fatG: num(m.fatG, 1_000),
    };
  });

  return {
    title: cleanText(ex.title, 120),
    meals,
    dailyTotals: totals(ex.dailyTotals),
    notes: cleanText(ex.generalNotes, 2000),
    aiWarnings: warnings.slice(0, 30),
  };
}

/** Loose match key for Arabic/English text (case, diacritics, letter variants). */
export function matchKey(s: string): string {
  return s
    .toLowerCase()
    .replace(/[ً-ْـ]/g, '')
    .replace(/[أإآ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/ى/g, 'ي')
    .split(/\s+/)
    // Drop the Arabic definite article so "الفول السوداني" matches "فول سوداني".
    .map((w) => (w.length > 3 && w.startsWith('ال') ? w.slice(2) : w))
    .join(' ')
    .trim();
}

/**
 * Consistency flags for review. These never change the plan: the dietitian's
 * numbers are kept as written and the user decides what to do.
 */
export function computeIssues(
  meals: MealData[],
  dailyTotals: TotalsData | undefined,
  allergies: string[] = [],
): IssueData[] {
  const issues: IssueData[] = [];
  if (meals.length === 0) issues.push({ code: 'NO_MEALS' });

  const allergyKeys = allergies.map((a) => ({ raw: a, key: matchKey(a) })).filter((a) => a.key.length >= 3);

  // A weekly plan repeats meal names every day; flag a missing time once per name.
  const timeFlagged = new Set<string>();
  meals.forEach((m, mealIndex) => {
    if (!m.time && !timeFlagged.has(matchKey(m.name))) {
      timeFlagged.add(matchKey(m.name));
      issues.push({ code: 'MISSING_TIME', mealIndex });
    }
    m.items.forEach((it, itemIndex) => {
      if (it.quantity === undefined) issues.push({ code: 'MISSING_QUANTITY', mealIndex, itemIndex });
      const text = matchKey(`${it.name} ${it.notes ?? ''}`);
      for (const a of allergyKeys) {
        if (text.includes(a.key)) {
          issues.push({ code: 'ALLERGY_CONFLICT', mealIndex, itemIndex, detail: a.raw.slice(0, 60) });
        }
      }
    });
    if (
      m.calories !== undefined &&
      m.proteinG !== undefined &&
      m.carbsG !== undefined &&
      m.fatG !== undefined
    ) {
      const computed = Math.round(4 * m.proteinG + 4 * m.carbsG + 9 * m.fatG);
      if (Math.abs(computed - m.calories) > Math.max(50, 0.15 * m.calories)) {
        issues.push({ code: 'MACRO_CALORIE_MISMATCH', mealIndex, detail: `${computed}/${m.calories}` });
      }
    }
  });

  // Daily totals are checked per day of the plan.
  const stated = dailyTotals?.calories;
  const length = cycleLength(meals);
  for (let day = 1; stated !== undefined && day <= length; day++) {
    const dayMeals = mealsForDay(meals, day);
    if (dayMeals.length === 0 || !dayMeals.every((m) => m.calories !== undefined)) continue;
    const sum = Math.round(dayMeals.reduce((s, m) => s + (m.calories ?? 0), 0));
    if (Math.abs(sum - stated) > Math.max(100, 0.1 * stated)) {
      issues.push({ code: 'DAILY_TOTAL_MISMATCH', detail: length > 1 ? `${sum}/${stated}/${day}` : `${sum}/${stated}` });
    }
  }
  return issues;
}

/** A meal's values: the dietitian's written numbers, else the AI estimate (flagged). */
export function mealNutrients(m: {
  calories?: number | null;
  proteinG?: number | null;
  carbsG?: number | null;
  fatG?: number | null;
  estimate?: { calories?: number | null; proteinG?: number | null; carbsG?: number | null; fatG?: number | null } | null;
}) {
  if (m.calories != null || m.estimate?.calories == null) {
    return { calories: m.calories ?? null, proteinG: m.proteinG ?? null, carbsG: m.carbsG ?? null, fatG: m.fatG ?? null, estimated: false };
  }
  const e = m.estimate;
  return { calories: e.calories ?? null, proteinG: e.proteinG ?? null, carbsG: e.carbsG ?? null, fatG: e.fatG ?? null, estimated: true };
}

/** Average daily calories of a plan (days that have values only); null when nothing is known. */
export function sumNutrientsForDays(meals: { day?: number; calories: number | null; estimated?: boolean }[]): number | null {
  const byDay = new Map<number, number>();
  for (const m of meals) if (m.calories != null) byDay.set(m.day ?? 0, (byDay.get(m.day ?? 0) ?? 0) + m.calories);
  const shared = byDay.get(0) ?? 0;
  byDay.delete(0);
  const days = byDay.size ? [...byDay.values()].map((v) => v + shared) : shared > 0 ? [shared] : [];
  return days.length ? Math.round(days.reduce((a, b) => a + b, 0) / days.length) : null;
}
