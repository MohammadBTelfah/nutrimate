/**
 * Deterministic health estimates. No AI involved.
 * BMR: Mifflin-St Jeor (1990). Results are population estimates, not diagnoses.
 */
export const GENDERS = ['male', 'female'] as const;
export const ACTIVITY_LEVELS = ['sedentary', 'light', 'moderate', 'active', 'very_active'] as const;
export const GOALS = ['lose', 'maintain', 'gain'] as const;

export type Gender = (typeof GENDERS)[number];
export type ActivityLevel = (typeof ACTIVITY_LEVELS)[number];
export type Goal = (typeof GOALS)[number];

export const ACTIVITY_FACTORS: Record<ActivityLevel, number> = {
  sedentary: 1.2,
  light: 1.375,
  moderate: 1.55,
  active: 1.725,
  very_active: 1.9,
};

export interface CalcInput {
  dateOfBirth: Date;
  gender: Gender;
  heightCm: number;
  weightKg: number;
  activityLevel: ActivityLevel;
  goal: Goal;
}

export type BmiCategory = 'underweight' | 'normal' | 'overweight' | 'obese';

export interface HealthEstimates {
  ageYears: number;
  bmi: number;
  bmiCategory: BmiCategory;
  bmrKcal: number;
  tdeeKcal: number;
  calorieTargetKcal: number;
  macros: { proteinG: number; carbsG: number; fatG: number };
  isEstimate: true;
  method: 'mifflin-st-jeor';
}

const round1 = (n: number) => Math.round(n * 10) / 10;
const round10 = (n: number) => Math.round(n / 10) * 10;

export function ageOn(dob: Date, today: Date = new Date()): number {
  let age = today.getUTCFullYear() - dob.getUTCFullYear();
  const m = today.getUTCMonth() - dob.getUTCMonth();
  if (m < 0 || (m === 0 && today.getUTCDate() < dob.getUTCDate())) age--;
  return age;
}

export function bmi(weightKg: number, heightCm: number): number {
  const m = heightCm / 100;
  return round1(weightKg / (m * m));
}

export function bmiCategory(value: number): BmiCategory {
  if (value < 18.5) return 'underweight';
  if (value < 25) return 'normal';
  if (value < 30) return 'overweight';
  return 'obese';
}

export function bmrMifflin(weightKg: number, heightCm: number, age: number, gender: Gender): number {
  return 10 * weightKg + 6.25 * heightCm - 5 * age + (gender === 'male' ? 5 : -161);
}

/**
 * Conservative targets: deficit ≤ 20% of TDEE (max 500 kcal) and never below BMR;
 * surplus ≤ 10% of TDEE (max 300 kcal).
 */
export function calorieTarget(tdee: number, bmr: number, goal: Goal): number {
  if (goal === 'lose') return Math.max(tdee - Math.min(500, tdee * 0.2), bmr);
  if (goal === 'gain') return tdee + Math.min(300, tdee * 0.1);
  return tdee;
}

/** Protein by g/kg (capped at 35% of kcal), fat 25% of kcal, carbs = remainder. */
export function macroTargets(kcal: number, weightKg: number, goal: Goal) {
  const perKg = goal === 'maintain' ? 1.2 : 1.6;
  const proteinG = Math.min(perKg * weightKg, (kcal * 0.35) / 4);
  const fatG = (kcal * 0.25) / 9;
  const carbsG = Math.max(0, (kcal - proteinG * 4 - fatG * 9) / 4);
  return { proteinG: Math.round(proteinG), carbsG: Math.round(carbsG), fatG: Math.round(fatG) };
}

export function computeEstimates(input: CalcInput, today: Date = new Date()): HealthEstimates {
  const ageYears = ageOn(input.dateOfBirth, today);
  const bmiValue = bmi(input.weightKg, input.heightCm);
  const bmr = bmrMifflin(input.weightKg, input.heightCm, ageYears, input.gender);
  const tdee = bmr * ACTIVITY_FACTORS[input.activityLevel];
  const target = round10(calorieTarget(tdee, bmr, input.goal));
  return {
    ageYears,
    bmi: bmiValue,
    bmiCategory: bmiCategory(bmiValue),
    bmrKcal: Math.round(bmr),
    tdeeKcal: Math.round(tdee),
    calorieTargetKcal: target,
    macros: macroTargets(target, input.weightKg, input.goal),
    isEstimate: true,
    method: 'mifflin-st-jeor',
  };
}
