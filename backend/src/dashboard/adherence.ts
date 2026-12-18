import { addDays } from '../common/day.js';

export interface AdherenceDay {
  date: string;
  planned: number;
  eaten: number;
  /** eaten / planned (0-1); null when the plan had nothing for that day. */
  ratio: number | null;
  onPlan: boolean;
}

/** A day counts as "on plan" when at least this share of its planned meals were eaten. */
export const ON_PLAN_RATIO = 0.8;

export function adherenceDay(date: string, planned: number, eaten: number): AdherenceDay {
  const ratio = planned > 0 ? Math.min(1, eaten / planned) : null;
  return { date, planned, eaten, ratio, onPlan: ratio != null && ratio >= ON_PLAN_RATIO };
}

/**
 * Consecutive on-plan days ending today, or ending yesterday while today is still open.
 * `days` is keyed by date; a missing or plan-less day breaks the streak.
 */
export function streak(today: string, days: Map<string, AdherenceDay>): number {
  let d = days.get(today)?.onPlan ? today : addDays(today, -1);
  let n = 0;
  while (days.get(d)?.onPlan) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}
