import { cleanText } from '../common/sanitize.js';

/** Known metrics with their canonical unit and accepted range (after conversion). */
export const METRICS = {
  weight: { unit: 'kg', min: 20, max: 400 },
  bodyFatPercent: { unit: '%', min: 1, max: 80 },
  bodyFatMass: { unit: 'kg', min: 0.5, max: 300 },
  skeletalMuscleMass: { unit: 'kg', min: 5, max: 150 },
  totalMuscleMass: { unit: 'kg', min: 5, max: 200 },
  fatFreeMass: { unit: 'kg', min: 10, max: 250 },
  bmi: { unit: 'kg/m²', min: 8, max: 100 },
  visceralFatLevel: { unit: 'level', min: 1, max: 60 },
  totalBodyWater: { unit: 'L', min: 5, max: 150 },
  bmr: { unit: 'kcal', min: 500, max: 5000 },
  waist: { unit: 'cm', min: 30, max: 250 },
  hip: { unit: 'cm', min: 30, max: 250 },
  waistHipRatio: { unit: 'ratio', min: 0.4, max: 2 },
  protein: { unit: 'kg', min: 1, max: 50 },
  minerals: { unit: 'kg', min: 0.5, max: 20 },
  // InBody result sheet extras.
  inbodyScore: { unit: 'points', min: 0, max: 100 },
  smi: { unit: 'kg/m²', min: 2, max: 25 },
  obesityDegree: { unit: '%', min: 30, max: 500 },
  recommendedCalories: { unit: 'kcal', min: 500, max: 8000 },
  // Weight control as printed by the device ("control" values are signed: − lose, + gain).
  targetWeight: { unit: 'kg', min: 20, max: 400 },
  weightControl: { unit: 'kg', min: -300, max: 300 },
  fatControl: { unit: 'kg', min: -300, max: 300 },
  muscleControl: { unit: 'kg', min: -100, max: 100 },
  // Segmental analysis: mass and % of the device's ideal, per body part.
  ...segments('lean', 100, 500),
  ...segments('fat', 150, 5000),
} as const;

/** Body parts of a segmental analysis, in report order. */
export const SEGMENTS = ['RightArm', 'LeftArm', 'Trunk', 'RightLeg', 'LeftLeg'] as const;

function segments<P extends 'lean' | 'fat'>(prefix: P, maxKg: number, maxPct: number) {
  const out = {} as Record<`${P}${(typeof SEGMENTS)[number]}` | `${P}${(typeof SEGMENTS)[number]}Pct`, { unit: string; min: number; max: number }>;
  for (const s of ['RightArm', 'LeftArm', 'Trunk', 'RightLeg', 'LeftLeg'] as const) {
    out[`${prefix}${s}`] = { unit: 'kg', min: 0, max: maxKg };
    out[`${prefix}${s}Pct`] = { unit: '%', min: 0, max: maxPct };
  }
  return out;
}

export type MetricKey = keyof typeof METRICS;
export const METRIC_KEYS = Object.keys(METRICS) as MetricKey[];
export const OTHER = 'other';
export const ALL_KEYS = [...METRIC_KEYS, OTHER] as const;
export const MAX_MEASUREMENTS = 80;

export interface MeasurementData {
  key: string;
  label?: string;
  value: number;
  unit: string;
  /** Normal range as printed by the device (canonical unit). Never computed by the app. */
  low?: number;
  high?: number;
}

const MASS = { kg: 1, kgs: 1, lb: 0.45359237, lbs: 0.45359237 };
const PCT = { '%': 1 };
const FACTORS = {
  inbodyScore: { points: 1, point: 1, pts: 1, '/100': 1 },
  smi: { 'kg/m2': 1, 'kg/m²': 1 },
  obesityDegree: PCT,
  recommendedCalories: { kcal: 1, cal: 1, kj: 1 / 4.184 },
  targetWeight: MASS,
  weightControl: MASS,
  fatControl: MASS,
  muscleControl: MASS,
  ...(Object.fromEntries(
    (['lean', 'fat'] as const).flatMap((p) =>
      ['RightArm', 'LeftArm', 'Trunk', 'RightLeg', 'LeftLeg'].flatMap((s) => [
        [`${p}${s}`, MASS],
        [`${p}${s}Pct`, PCT],
      ]),
    ),
  ) as Record<string, Record<string, number>>),
  weight: MASS,
  bodyFatMass: MASS,
  skeletalMuscleMass: MASS,
  totalMuscleMass: MASS,
  fatFreeMass: MASS,
  protein: MASS,
  minerals: MASS,
  totalBodyWater: { l: 1, liter: 1, litre: 1, liters: 1, kg: 1, lb: 0.45359237, lbs: 0.45359237 },
  bodyFatPercent: { '%': 1 },
  bmi: { 'kg/m2': 1, 'kg/m²': 1 },
  visceralFatLevel: { level: 1 },
  bmr: { kcal: 1, cal: 1, kj: 1 / 4.184 },
  waist: { cm: 1, in: 2.54, inch: 2.54, inches: 2.54 },
  hip: { cm: 1, in: 2.54, inch: 2.54, inches: 2.54 },
  waistHipRatio: { ratio: 1 },
} as unknown as Record<MetricKey, Record<string, number>>;

const round2 = (n: number) => Math.round(n * 100) / 100;

/**
 * Convert a known metric to its canonical unit. A missing unit is read as the
 * canonical one (the user sees and confirms units during review). Returns null
 * when the unit can't be converted.
 */
export function toCanonical(key: MetricKey, value: number, unit: string | null | undefined): number | null {
  if (!Number.isFinite(value)) return null;
  const u = (unit ?? '').trim().toLowerCase().replace(/\s+/g, '');
  if (u === '') return round2(value);
  const f = FACTORS[key][u];
  return f === undefined ? null : round2(value * f);
}

export function inRange(key: MetricKey, value: number) {
  const m = METRICS[key];
  return value >= m.min && value <= m.max;
}

export const isMetricKey = (k: string): k is MetricKey => k in METRICS;

/**
 * Check a user-submitted list: known keys once each and within range,
 * "other" entries need a label. Returns the first problem as a code, or null.
 */
export function validateMeasurements(list: MeasurementData[]): string | null {
  const seen = new Set<string>();
  for (const m of list) {
    if (isMetricKey(m.key)) {
      if (seen.has(m.key)) return `DUPLICATE_METRIC:${m.key}`;
      seen.add(m.key);
      if (!inRange(m.key, m.value)) return `OUT_OF_RANGE:${m.key}`;
      if ((m.low === undefined) !== (m.high === undefined) || (m.low !== undefined && m.low > m.high!)) {
        return `INVALID_RANGE:${m.key}`;
      }
    } else if (m.key === OTHER) {
      if (!m.label) return 'OTHER_NEEDS_LABEL';
      if (m.low !== undefined || m.high !== undefined) return 'INVALID_RANGE:other';
      if (m.value < 0 || m.value > 100_000) return 'OUT_OF_RANGE:other';
    } else {
      return `UNKNOWN_METRIC:${m.key}`;
    }
  }
  return null;
}

/** Canonical units for known keys; free text (cleaned) for "other". */
export function canonicalize(
  list: { key: string; label?: string; value: number; unit?: string; low?: number; high?: number }[],
): MeasurementData[] {
  return list.map((m) =>
    isMetricKey(m.key)
      ? {
          key: m.key,
          value: round2(m.value),
          unit: METRICS[m.key].unit,
          ...(m.low !== undefined ? { low: round2(m.low) } : {}),
          ...(m.high !== undefined ? { high: round2(m.high) } : {}),
        }
      : { key: OTHER, label: cleanText(m.label, 60), value: round2(m.value), unit: cleanText(m.unit, 20) ?? '', ...(m.low !== undefined ? { low: m.low } : {}), ...(m.high !== undefined ? { high: m.high } : {}) },
  );
}

/** What the user changed relative to the AI reading (stored as "corrections"). */
export function diffCorrections(extracted: MeasurementData[], confirmed: MeasurementData[]) {
  const id = (m: MeasurementData) => (m.key === OTHER ? `other:${m.label ?? ''}` : m.key);
  const before = new Map(extracted.map((m) => [id(m), m]));
  const after = new Map(confirmed.map((m) => [id(m), m]));
  const out: { key: string; label?: string; from?: number; to?: number }[] = [];
  for (const [k, a] of after) {
    const b = before.get(k);
    if (!b || b.value !== a.value) out.push({ key: a.key, label: a.label, from: b?.value, to: a.value });
  }
  for (const [k, b] of before) if (!after.has(k)) out.push({ key: b.key, label: b.label, from: b.value });
  return out;
}
