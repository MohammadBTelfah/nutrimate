import { autoWaterGoal } from './water.service.js';

describe('autoWaterGoal', () => {
  it('35 ml per kg, rounded to 50 ml, clamped to 1.5-4.5 L', () => {
    expect(autoWaterGoal(80)).toBe(2800);
    expect(autoWaterGoal(71)).toBe(2500);
    expect(autoWaterGoal(30)).toBe(1500);
    expect(autoWaterGoal(200)).toBe(4500);
  });
  it('no weight, no goal', () => {
    expect(autoWaterGoal(null)).toBeNull();
    expect(autoWaterGoal(0)).toBeNull();
  });
});
