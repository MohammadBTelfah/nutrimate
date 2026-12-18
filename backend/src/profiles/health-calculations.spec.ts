import {
  ageOn,
  bmi,
  bmiCategory,
  bmrMifflin,
  calorieTarget,
  computeEstimates,
  macroTargets,
} from './health-calculations.js';

const today = new Date('2026-12-17T00:00:00Z');

describe('health calculations', () => {
  it('computes age correctly around birthdays', () => {
    expect(ageOn(new Date('2000-12-17'), today)).toBe(26);
    expect(ageOn(new Date('2000-12-18'), today)).toBe(25);
  });

  it('computes BMI and category', () => {
    expect(bmi(80, 180)).toBe(24.7);
    expect(bmiCategory(18.4)).toBe('underweight');
    expect(bmiCategory(24.9)).toBe('normal');
    expect(bmiCategory(25)).toBe('overweight');
    expect(bmiCategory(30)).toBe('obese');
  });

  it('matches published Mifflin-St Jeor values', () => {
    // 10*80 + 6.25*180 - 5*30 + 5 = 1780
    expect(bmrMifflin(80, 180, 30, 'male')).toBe(1780);
    // 10*60 + 6.25*165 - 5*30 - 161 = 1320.25
    expect(bmrMifflin(60, 165, 30, 'female')).toBeCloseTo(1320.25);
  });

  it('caps deficit at 500 kcal / 20% and never goes below BMR', () => {
    expect(calorieTarget(3000, 1800, 'lose')).toBe(2500);
    expect(calorieTarget(1600, 1300, 'lose')).toBe(1300); // 20% of 1600 = 320 → 1280 < BMR
    expect(calorieTarget(2000, 1500, 'maintain')).toBe(2000);
    expect(calorieTarget(3500, 1800, 'gain')).toBe(3800);
    expect(calorieTarget(2000, 1500, 'gain')).toBe(2200);
  });

  it('macros add up to roughly the calorie target', () => {
    const m = macroTargets(2000, 80, 'lose');
    const kcal = m.proteinG * 4 + m.carbsG * 4 + m.fatG * 9;
    expect(Math.abs(kcal - 2000)).toBeLessThan(15);
    expect(m.proteinG).toBe(128);
  });

  it('caps protein at 35% of calories for heavy users on low targets', () => {
    const m = macroTargets(1500, 150, 'lose');
    expect(m.proteinG).toBeLessThanOrEqual(Math.round((1500 * 0.35) / 4));
    expect(m.carbsG).toBeGreaterThanOrEqual(0);
  });

  it('produces a full, flagged estimate', () => {
    const e = computeEstimates(
      { dateOfBirth: new Date('1996-01-01'), gender: 'male', heightCm: 180, weightKg: 80, activityLevel: 'moderate', goal: 'lose' },
      today,
    );
    expect(e.ageYears).toBe(30);
    expect(e.bmrKcal).toBe(1780);
    expect(e.tdeeKcal).toBe(2759);
    expect(e.calorieTargetKcal).toBe(2260);
    expect(e.isEstimate).toBe(true);
  });
});
