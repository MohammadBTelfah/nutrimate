import type { ServingUnit } from './food.schema.js';

/**
 * Starter entries. None is marked verified: the values are typical reference
 * figures that were not checked against a label or the cited database for this
 * app, and mixed dishes vary a lot by recipe. The app shows the source and an
 * "unverified" badge so they are never presented as facts.
 */
export interface SeedFood {
  seedId: string;
  nameEn: string;
  nameAr: string;
  servingAmount: number;
  servingUnit: ServingUnit;
  calories: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
  source: string;
}

const USDA = 'USDA FoodData Central, typical values (not checked against a label)';
const DISH = 'Rough estimate: home recipes vary widely (not verified)';

export const SEED_FOODS: SeedFood[] = [
  { seedId: 'rice-white-cooked', nameEn: 'Rice, white, cooked', nameAr: 'أرز أبيض مطبوخ', servingAmount: 100, servingUnit: 'g', calories: 130, proteinG: 2.7, carbsG: 28.2, fatG: 0.3, source: USDA },
  { seedId: 'egg-boiled', nameEn: 'Egg, whole, boiled (large)', nameAr: 'بيضة مسلوقة (كبيرة)', servingAmount: 1, servingUnit: 'piece', calories: 78, proteinG: 6.3, carbsG: 0.6, fatG: 5.3, source: USDA },
  { seedId: 'tuna-water', nameEn: 'Tuna, canned in water, drained', nameAr: 'تونة معلبة بالماء، مصفاة', servingAmount: 100, servingUnit: 'g', calories: 116, proteinG: 25.5, carbsG: 0, fatG: 0.8, source: USDA },
  { seedId: 'oats-dry', nameEn: 'Oats, rolled, dry', nameAr: 'شوفان (جاف)', servingAmount: 100, servingUnit: 'g', calories: 379, proteinG: 13.2, carbsG: 67.7, fatG: 6.5, source: USDA },
  { seedId: 'chicken-breast-grilled', nameEn: 'Chicken breast, grilled, skinless', nameAr: 'صدر دجاج مشوي بدون جلد', servingAmount: 100, servingUnit: 'g', calories: 165, proteinG: 31, carbsG: 0, fatG: 3.6, source: USDA },
  { seedId: 'hummus', nameEn: 'Hummus', nameAr: 'حمص بطحينة', servingAmount: 100, servingUnit: 'g', calories: 166, proteinG: 7.9, carbsG: 14.3, fatG: 9.6, source: USDA },
  { seedId: 'falafel', nameEn: 'Falafel', nameAr: 'فلافل', servingAmount: 100, servingUnit: 'g', calories: 333, proteinG: 13.3, carbsG: 31.8, fatG: 17.8, source: USDA },
  { seedId: 'pita-white', nameEn: 'Arabic bread (pita), white', nameAr: 'خبز عربي أبيض', servingAmount: 100, servingUnit: 'g', calories: 275, proteinG: 9.1, carbsG: 55.7, fatG: 1.2, source: USDA },
  { seedId: 'milk-whole', nameEn: 'Milk, whole', nameAr: 'حليب كامل الدسم', servingAmount: 100, servingUnit: 'ml', calories: 61, proteinG: 3.2, carbsG: 4.8, fatG: 3.3, source: USDA },
  { seedId: 'yogurt-plain-whole', nameEn: 'Yogurt, plain, whole milk', nameAr: 'لبن رايب كامل الدسم', servingAmount: 100, servingUnit: 'g', calories: 61, proteinG: 3.5, carbsG: 4.7, fatG: 3.3, source: USDA },
  { seedId: 'olive-oil', nameEn: 'Olive oil', nameAr: 'زيت زيتون', servingAmount: 1, servingUnit: 'tbsp', calories: 119, proteinG: 0, carbsG: 0, fatG: 13.5, source: USDA },
  { seedId: 'apple', nameEn: 'Apple, raw', nameAr: 'تفاح', servingAmount: 100, servingUnit: 'g', calories: 52, proteinG: 0.3, carbsG: 13.8, fatG: 0.2, source: USDA },
  { seedId: 'banana', nameEn: 'Banana, raw', nameAr: 'موز', servingAmount: 100, servingUnit: 'g', calories: 89, proteinG: 1.1, carbsG: 22.8, fatG: 0.3, source: USDA },
  { seedId: 'cucumber', nameEn: 'Cucumber, raw', nameAr: 'خيار', servingAmount: 100, servingUnit: 'g', calories: 15, proteinG: 0.7, carbsG: 3.6, fatG: 0.1, source: USDA },
  { seedId: 'tomato', nameEn: 'Tomato, raw', nameAr: 'بندورة', servingAmount: 100, servingUnit: 'g', calories: 18, proteinG: 0.9, carbsG: 3.9, fatG: 0.2, source: USDA },
  { seedId: 'dates-medjool', nameEn: 'Dates, Medjool', nameAr: 'تمر مجهول', servingAmount: 100, servingUnit: 'g', calories: 277, proteinG: 1.8, carbsG: 75, fatG: 0.2, source: USDA },
  { seedId: 'mansaf', nameEn: 'Mansaf (lamb, jameed, rice)', nameAr: 'منسف', servingAmount: 100, servingUnit: 'g', calories: 190, proteinG: 10, carbsG: 18, fatG: 9, source: DISH },
  { seedId: 'maqluba', nameEn: 'Maqluba (chicken, rice, vegetables)', nameAr: 'مقلوبة', servingAmount: 100, servingUnit: 'g', calories: 170, proteinG: 7, carbsG: 20, fatG: 7, source: DISH },
  { seedId: 'musakhan', nameEn: 'Musakhan (chicken, onion, taboon bread)', nameAr: 'مسخن', servingAmount: 100, servingUnit: 'g', calories: 250, proteinG: 12, carbsG: 22, fatG: 13, source: DISH },
];
