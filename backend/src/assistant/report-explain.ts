import { z } from 'zod';

export interface MetricIn {
  key: string;
  label?: string | null;
  value: number;
  unit: string;
  low?: number | null;
  high?: number | null;
}

/** What the AI gets: this visit's values (with printed ranges) next to the previous visit's. */
export function reportComparison(
  current: { visitDate: string | null; measurements: MetricIn[] },
  previous: { visitDate: string | null; measurements: MetricIn[] } | null,
) {
  const prevOf = (m: MetricIn) =>
    previous?.measurements.find((p) => p.key === m.key && (m.key !== 'other' || p.label === m.label) && p.unit === m.unit);
  const days =
    current.visitDate && previous?.visitDate
      ? Math.round((Date.parse(current.visitDate) - Date.parse(previous.visitDate)) / 86_400_000)
      : null;
  return {
    visitDate: current.visitDate,
    previousVisitDate: previous?.visitDate ?? null,
    daysBetween: days,
    metrics: current.measurements.map((m) => {
      const p = prevOf(m);
      return {
        metric: m.key === 'other' ? (m.label ?? 'other') : m.key,
        unit: m.unit,
        value: m.value,
        printedNormalRange: m.low != null && m.high != null ? [m.low, m.high] : null,
        previous: p?.value ?? null,
        change: p ? Math.round((m.value - p.value) * 100) / 100 : null,
      };
    }),
  };
}

export const ReportExplanationSchema = z.object({
  headline: z.string(),
  changes: z.array(z.string()),
  meaning: z.array(z.string()),
  focus: z.array(z.string()),
});

export const REPORT_EXPLAIN_SYSTEM = `You explain a body composition (InBody-style) report to the person it belongs to, in plain language, inside a nutrition app.

You get this visit's values, the device's printed normal range for some of them, and (when there is one) the previous visit's values with the change.

Rules:
- Use only the numbers given; never invent values, ranges or causes. Keep signs: say "went down by 1.2 kg", not "-1.2".
- headline: one sentence on the overall picture (with a previous visit: what changed most; without: where they stand).
- changes: when there is a previous visit, up to 8 short points on what changed, most important first. Break weight change into fat mass, muscle (skeletal muscle mass) and body water when those are given, e.g. "You lost 1.5 kg: about 1.2 kg fat and 0.3 kg water; muscle stayed the same". If there is no previous visit, return an empty list.
- meaning: up to 8 short points explaining the main values in simple words: what each measures and whether it is under, within or over the printed normal range. Without a printed range, describe the value without judging it. InBody Score, segmental lean/fat (arms, trunk, legs) and weight/fat/muscle control values (− lose, + gain, as the device suggests) when present.
- focus: up to 4 practical, encouraging points for the coming week (e.g. keep protein from the plan, strength training to keep muscle, consistent water). Short-term changes can include water shifts; say so when the change is small or over a few days.
- No diagnosis or medical advice; for health concerns suggest their dietitian or doctor. Never suggest changing the dietitian's plan.
- Write in the requested language (for Arabic: simple, friendly Arabic, numbers as digits).`;
