import { normalizeBodyExtraction, type BodyExtraction } from './extraction.schema.js';
import { canonicalize, diffCorrections, toCanonical, validateMeasurements } from './metrics.js';

const ex = (over: Partial<BodyExtraction> = {}): BodyExtraction => ({
  isBodyCompositionReport: true,
  visitDate: '2026-11-20',
  device: 'InBody 570',
  measurements: [],
  warnings: [],
  ...over,
});

describe('toCanonical', () => {
  it('converts imperial units and keeps canonical ones', () => {
    expect(toCanonical('weight', 200, 'lbs')).toBe(90.72);
    expect(toCanonical('waist', 32, 'in')).toBe(81.28);
    expect(toCanonical('weight', 85.4, 'kg')).toBe(85.4);
    expect(toCanonical('totalBodyWater', 40, 'L')).toBe(40);
    expect(toCanonical('bodyFatPercent', 22, null)).toBe(22);
  });

  it('returns null for units it cannot convert', () => {
    expect(toCanonical('weight', 12, 'stone')).toBeNull();
    expect(toCanonical('bodyFatPercent', 22, 'kg')).toBeNull();
  });
});

describe('normalizeBodyExtraction', () => {
  it('keeps only present, valid metrics (never fills in missing ones)', () => {
    const out = normalizeBodyExtraction(
      ex({
        measurements: [
          { key: 'weight', label: 'Weight', value: 85.4, unit: 'kg', rangeLow: null, rangeHigh: null },
          { key: 'weight', label: 'Weight', value: 99, unit: 'kg', rangeLow: null, rangeHigh: null },
          { key: 'bodyFatPercent', label: 'PBF', value: 450, unit: '%', rangeLow: null, rangeHigh: null },
          { key: 'bmr', label: 'BMR', value: 7000, unit: 'kJ', rangeLow: null, rangeHigh: null },
          { key: 'other', label: 'Phase angle', value: 5.6, unit: '°', rangeLow: null, rangeHigh: null },
          { key: 'other', label: null, value: 1, unit: null, rangeLow: null, rangeHigh: null },
        ],
      }),
    );
    expect(out.measurements).toEqual([
      { key: 'weight', value: 85.4, unit: 'kg' },
      { key: 'bmr', value: 1673.04, unit: 'kcal' },
      { key: 'other', label: 'Phase angle', value: 5.6, unit: '°' },
    ]);
    expect(out.aiWarnings).toContain('OUT_OF_RANGE:bodyFatPercent');
    expect(out.device).toBe('InBody 570');
  });

  it('drops impossible or future visit dates', () => {
    const now = new Date('2026-12-17T00:00:00Z');
    expect(normalizeBodyExtraction(ex({ visitDate: '2026-02-30' }), now).visitDate).toBeUndefined();
    expect(normalizeBodyExtraction(ex({ visitDate: '2027-01-01' }), now).visitDate).toBeUndefined();
    expect(normalizeBodyExtraction(ex({ visitDate: '20/11/2026' }), now).visitDate).toBeUndefined();
    expect(normalizeBodyExtraction(ex(), now).visitDate).toBe('2026-11-20');
  });
});

describe('validateMeasurements / canonicalize', () => {
  it('forces canonical units for known metrics', () => {
    expect(canonicalize([{ key: 'weight', value: 80, unit: 'lb' }])).toEqual([{ key: 'weight', value: 80, unit: 'kg' }]);
  });

  it.each([
    [[{ key: 'weight', value: 80, unit: 'kg' }, { key: 'weight', value: 81, unit: 'kg' }], 'DUPLICATE_METRIC:weight'],
    [[{ key: 'bodyFatPercent', value: 95, unit: '%' }], 'OUT_OF_RANGE:bodyFatPercent'],
    [[{ key: 'other', value: 1, unit: '' }], 'OTHER_NEEDS_LABEL'],
    [[{ key: 'height', value: 1, unit: '' }], 'UNKNOWN_METRIC:height'],
  ])('rejects %j', (list, code) => {
    expect(validateMeasurements(list)).toBe(code);
  });
});

describe('diffCorrections', () => {
  it('records edited, added and removed values', () => {
    const ai = [
      { key: 'weight', value: 85.4, unit: 'kg' },
      { key: 'bmi', value: 27, unit: 'kg/m²' },
    ];
    const user = [
      { key: 'weight', value: 84.5, unit: 'kg' },
      { key: 'waist', value: 90, unit: 'cm' },
    ];
    expect(diffCorrections(ai, user)).toEqual([
      { key: 'weight', label: undefined, from: 85.4, to: 84.5 },
      { key: 'waist', label: undefined, from: undefined, to: 90 },
      { key: 'bmi', label: undefined, from: 27 },
    ]);
  });
});

describe('InBody extras', () => {
  const x = (key: string, value: number, unit: string | null, rangeLow: number | null = null, rangeHigh: number | null = null) =>
    ({ key, label: null, value, unit, rangeLow, rangeHigh }) as never;

  it('keeps printed normal ranges, signed control values and segmental values', () => {
    const out = normalizeBodyExtraction(
      ex({
        measurements: [
          x('totalBodyWater', 53.5, 'L', 37.4, 45.8),
          x('waistHipRatio', 1.09, null, 0.8, 0.9),
          x('inbodyScore', 37, 'points'),
          x('weightControl', -59.4, 'kg'),
          x('muscleControl', 0, 'kg'),
          x('leanLeftArm', 4.64, 'kg'),
          x('fatTrunkPct', 739.2, '%'),
          x('bmi', 48, 'kg/m2', 25, 18.5),
        ],
      }),
    );
    expect(out.measurements).toEqual([
      { key: 'totalBodyWater', value: 53.5, unit: 'L', low: 37.4, high: 45.8 },
      { key: 'waistHipRatio', value: 1.09, unit: 'ratio', low: 0.8, high: 0.9 },
      { key: 'inbodyScore', value: 37, unit: 'points' },
      { key: 'weightControl', value: -59.4, unit: 'kg' },
      { key: 'muscleControl', value: 0, unit: 'kg' },
      { key: 'leanLeftArm', value: 4.64, unit: 'kg' },
      { key: 'fatTrunkPct', value: 739.2, unit: '%' },
      // A reversed range is dropped; the value is kept.
      { key: 'bmi', value: 48, unit: 'kg/m²' },
    ]);
  });

  it('rejects one-sided or reversed ranges and negative values outside control metrics', () => {
    expect(validateMeasurements([{ key: 'weight', value: 80, unit: 'kg', low: 60 }])).toBe('INVALID_RANGE:weight');
    expect(validateMeasurements([{ key: 'weight', value: 80, unit: 'kg', low: 70, high: 60 }])).toBe('INVALID_RANGE:weight');
    expect(validateMeasurements([{ key: 'weight', value: -80, unit: 'kg' }])).toBe('OUT_OF_RANGE:weight');
    expect(validateMeasurements([{ key: 'fatControl', value: -20, unit: 'kg' }])).toBeNull();
  });
});

