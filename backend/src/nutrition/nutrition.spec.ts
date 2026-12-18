import { energyFromMacros, remaining, scaleNutrients, sumNutrients } from './nutrition.js';

describe('nutrition engine', () => {
  it('scales per-serving values to the amount eaten', () => {
    expect(scaleNutrients({ calories: 130, proteinG: 2.7, carbsG: 28.2, fatG: 0.3 }, 100, 150)).toEqual({
      calories: 195,
      proteinG: 4.1,
      carbsG: 42.3,
      fatG: 0.5,
    });
    expect(scaleNutrients({ calories: 78, proteinG: null, carbsG: 0.6, fatG: 5.3 }, 1, 2).proteinG).toBeNull();
  });

  it('rejects zero servings', () => {
    expect(() => scaleNutrients({ calories: 1, proteinG: 1, carbsG: 1, fatG: 1 }, 0, 1)).toThrow(RangeError);
  });

  it('sums known values and counts incomplete items', () => {
    expect(
      sumNutrients([
        { calories: 195, proteinG: 4.1, carbsG: 42.3, fatG: 0.5 },
        { calories: 165.25, proteinG: null, carbsG: 0, fatG: 3.6 },
        {},
      ]),
    ).toEqual({ calories: 360.3, proteinG: 4.1, carbsG: 42.3, fatG: 4.1, incompleteItems: 2 });
  });

  it('remaining can go negative and is null without a target', () => {
    expect(remaining(2000, 2250.5)).toBe(-250.5);
    expect(remaining(null, 100)).toBeNull();
  });

  it('energy from macros', () => {
    expect(energyFromMacros({ proteinG: 10, carbsG: 20, fatG: 5 })).toBe(165);
    expect(energyFromMacros({ proteinG: 10, carbsG: null, fatG: 5 })).toBeNull();
  });
});
