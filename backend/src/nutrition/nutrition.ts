/**
 * Nutrition calculation engine. Plain arithmetic only (no AI). Unknown values
 * stay unknown (null): they are never guessed, and totals say how many items
 * had no data so the app can show the total as incomplete.
 */
export interface Nutrients {
  calories: number | null;
  proteinG: number | null;
  carbsG: number | null;
  fatG: number | null;
}
export const NUTRIENT_KEYS = ['calories', 'proteinG', 'carbsG', 'fatG'] as const;
export type NutrientKey = (typeof NUTRIENT_KEYS)[number];

/** Where an item's numbers come from; kept separate and never mixed up. */
export const BASES = ['verified', 'database', 'custom', 'plan', 'user', 'estimate'] as const;
export type Basis = (typeof BASES)[number];

export interface Totals {
  calories: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
  /** Items with at least one unknown value (the total is then a lower bound). */
  incompleteItems: number;
}

export const round1 = (n: number) => Math.round(n * 10) / 10;

/** Values of a food per its reference serving, scaled to the amount eaten (same unit). */
export function scaleNutrients(perServing: Nutrients, servingAmount: number, amount: number): Nutrients {
  if (!(servingAmount > 0) || !(amount >= 0)) throw new RangeError('amount and serving must be positive');
  const f = amount / servingAmount;
  const out = {} as Nutrients;
  for (const k of NUTRIENT_KEYS) {
    const v = perServing[k];
    out[k] = v == null ? null : round1(v * f);
  }
  return out;
}

export function sumNutrients(items: Partial<Nutrients>[]): Totals {
  const t: Totals = { calories: 0, proteinG: 0, carbsG: 0, fatG: 0, incompleteItems: 0 };
  for (const i of items) {
    let missing = false;
    for (const k of NUTRIENT_KEYS) {
      const v = i[k];
      if (v == null) missing = true;
      else t[k] += v;
    }
    if (missing) t.incompleteItems++;
  }
  for (const k of NUTRIENT_KEYS) t[k] = round1(t[k]);
  return t;
}

/** Target minus consumed (negative when over). Null when there is no target. */
export function remaining(target: number | null | undefined, consumed: number): number | null {
  return target == null ? null : round1(target - consumed);
}

/** Energy implied by macros (4/4/9 kcal per gram); null if any macro is unknown. */
export function energyFromMacros(n: Pick<Nutrients, 'proteinG' | 'carbsG' | 'fatG'>): number | null {
  if (n.proteinG == null || n.carbsG == null || n.fatG == null) return null;
  return round1(n.proteinG * 4 + n.carbsG * 4 + n.fatG * 9);
}
