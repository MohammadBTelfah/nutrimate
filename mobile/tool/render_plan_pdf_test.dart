// Renders a sample plan PDF with made-up data for a visual check:
//   flutter test tool/render_plan_pdf_test.dart --dart-define=OUT=<file.pdf> --dart-define=FONT=<arabic.ttf>
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrimate/features/nutrition_plans/domain/nutrition_plan.dart';
import 'package:nutrimate/features/nutrition_plans/presentation/plan_pdf.dart';
import 'package:nutrimate/l10n/app_localizations.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  test('render sample plan pdf', () async {
    const out = String.fromEnvironment('OUT');
    const fontPath = String.fromEnvironment('FONT');
    if (out.isEmpty || fontPath.isEmpty) return;
    final font = pw.Font.ttf(File(fontPath).readAsBytesSync().buffer.asByteData());
    const meals = ['الفطور', 'سناك', 'الغداء', 'سناك', 'العشاء'];
    const foods = [
      [PlanItem(name: 'خبز أسمر', quantity: 1, unit: 'رغيف'), PlanItem(name: 'لبنة', quantity: 2, unit: 'ملعقة'), PlanItem(name: 'خيار وبندورة')],
      [PlanItem(name: 'تفاحة', quantity: 1, unit: 'حبة'), PlanItem(name: 'لوز', quantity: 10, unit: 'حبات')],
      [PlanItem(name: 'صدر دجاج مشوي', quantity: 150, unit: 'غ'), PlanItem(name: 'رز أو برغل', quantity: 0.5, unit: 'كوب'), PlanItem(name: 'سلطة خضراء')],
      [PlanItem(name: 'لبن', quantity: 1, unit: 'كوب')],
      [PlanItem(name: 'بيض مسلوق', quantity: 2, unit: 'حبة'), PlanItem(name: 'خضار مشكلة')],
    ];
    final plan = NutritionPlan(
      id: 'x', title: 'جدول الأسبوع (AI)', status: PlanStatus.confirmed, isActive: false, generated: true,
      createdAt: DateTime(2026, 12, 18), notes: 'اشرب 8 أكواب مي يومياً. ابعد عن المقالي.',
      meals: [
        for (var d = 1; d <= 7; d++)
          for (var i = 0; i < 5; i++)
            PlanMeal(id: '$d$i', name: meals[i], day: d, time: ['08:00', '11:00', '14:00', '17:00', '20:00'][i], items: foods[i],
                estimate: MacroTotals(calories: [420, 180, 610, 150, 380][i] + d * 5, proteinG: 20, carbsG: 40, fatG: 10)),
      ],
    );
    final bytes = await buildPlanPdf(plan, lookupAppLocalizations(const Locale('ar')), (base: font, bold: font, fallback: <pw.Font>[]),
        File('assets/brand/icon.png').readAsBytesSync(), DateTime(2026, 12, 18));
    File(out).writeAsBytesSync(bytes);
  });
}
