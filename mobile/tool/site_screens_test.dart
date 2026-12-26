// Renders the real app screens with demo data for the website.
// Not part of the test suite. Run from mobile/:
//   SITE_LANG=ar SITE_FONTS=<folder with full-Regular/Medium/Bold.ttf> flutter test tool/site_screens_test.dart --update-goldens
// See docs/deployment.md.
import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/nutrition_plans/domain/nutrition_plan.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/features/tracking/domain/tracking.dart';

import '../test/fakes.dart';
import '../test/plans_test.dart' show FakePlans, plan;

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(File(f).readAsBytes().then((b) => ByteData.sublistView(b)));
  }
  await l.load();
}

PlanItem _i(String name, double q, String unit) => PlanItem(name: name, quantity: q, unit: unit);

List<PlanMeal> _day(bool ar, {int? day, bool estimate = false}) {
  PlanMeal m(String id, String a, String e, String time, double kcal, List<PlanItem> items) => PlanMeal(
        id: '$id${day ?? ''}',
        name: ar ? a : e,
        day: day,
        time: time,
        items: items,
        calories: estimate ? null : kcal,
        estimate: estimate ? MacroTotals(calories: kcal, proteinG: 24, carbsG: 48, fatG: 14) : null,
      );
  return [
    m('b', 'الفطور', 'Breakfast', '08:00', 420, [
      _i(ar ? 'لبنة' : 'Labneh', 3, ar ? 'ملعقة' : 'tbsp'),
      _i(ar ? 'خبز أسمر' : 'Brown bread', 1, ar ? 'رغيف' : 'loaf'),
      _i(ar ? 'خيار' : 'Cucumber', 2, ar ? 'حبة' : 'pcs'),
    ]),
    m('s', 'وجبة خفيفة', 'Snack', '11:00', 160, [_i(ar ? 'تفاح' : 'Apple', 1, ar ? 'حبة' : 'pc')]),
    m('l', 'الغداء', 'Lunch', '14:00', 640, [
      _i(ar ? 'صدر دجاج مشوي' : 'Grilled chicken breast', 150, ar ? 'غم' : 'g'),
      _i(ar ? 'أرز مطبوخ' : 'Cooked rice', 6, ar ? 'ملعقة' : 'tbsp'),
      _i(ar ? 'سلطة خضراء' : 'Green salad', 1, ar ? 'صحن' : 'plate'),
    ]),
    m('d', 'العشاء', 'Dinner', '19:30', 380, [
      _i(ar ? 'شوربة عدس' : 'Lentil soup', 1, ar ? 'صحن' : 'bowl'),
      _i(ar ? 'لبن' : 'Yogurt', 1, ar ? 'كوب' : 'cup'),
    ]),
  ];
}

final _sami = HealthProfile(
  fullName: 'سامي',
  dateOfBirth: sampleProfile.dateOfBirth,
  gender: sampleProfile.gender,
  heightCm: sampleProfile.heightCm,
  weightKg: sampleProfile.weightKg,
  targetWeightKg: sampleProfile.targetWeightKg,
  activityLevel: sampleProfile.activityLevel,
  goal: sampleProfile.goal,
  sleepTime: sampleProfile.sleepTime,
  wakeTime: sampleProfile.wakeTime,
);

void main() {
  final fonts = Platform.environment['SITE_FONTS']!;
  final sdk = '${File(Platform.resolvedExecutable).parent.path}/../../../../bin/cache/artifacts/material_fonts';
  final material = Platform.environment['MATERIAL_FONTS'] ?? sdk;
  // The families are process-wide, so each language runs separately: SITE_LANG=ar|en.
  final ar = (Platform.environment['SITE_LANG'] ?? 'ar') == 'ar';

  setUpAll(() async {
    await _font('MaterialIcons', ['$material/materialicons-regular.otf']);
    final naskh = [for (final w in ['Regular', 'Medium', 'Bold']) '$fonts/full-$w.ttf'];
    final text = ar ? naskh : [for (final w in ['regular', 'medium', 'bold']) '$material/roboto-$w.ttf'];
    await _font('Naskh', naskh);
    await _font('Roboto', text);
  });

  Future<void> shot(WidgetTester tester, String route, String name, {List<NutritionPlan>? plans, FakeTracking? tracking}) async {
    debugDisableShadows = false;
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(824, 1784);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await buildApp(
      auth: FakeAuth(AuthStage.signedIn),
      profiles: FakeProfiles(bundle: ProfileBundle(ar ? _sami : sampleProfile, sampleEstimates)),
      plans: FakePlans(plans ?? []),
      tracking: tracking,
      prefs: {'app_locale': ar ? 'ar' : 'en', 'theme_mode': 'light'},
    ));
    await tester.pumpAndSettle();
    if (route != '/home') {
      GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route);
      await tester.pumpAndSettle();
    }
    // Real image decoding (the logo) needs real async.
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pumpAndSettle();
    // Tests have no system fonts: text without a family, and the 'العربية' switch, get theirs by hand.
    for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
      final span = p.text;
      if (span is! TextSpan || span.style == null) continue;
      final arabic = !ar && span.toPlainText() == 'العربية';
      if (arabic || span.style!.fontFamily == null) {
        p.text = TextSpan(text: span.text, children: span.children, style: span.style!.copyWith(fontFamily: arabic ? 'Naskh' : 'Roboto'));
      }
    }
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../website/.shots/$name-${ar ? 'ar' : 'en'}.png'));
    debugDisableShadows = true;
  }

  final title = ar ? 'خطة الأخصائي' : 'Dietitian plan';

  testWidgets('review', (t) => shot(t, '/plans/r1', 'review', plans: [
        plan('r1', status: PlanStatus.review, title: title, meals: _day(ar)),
      ]));

  testWidgets('week', (t) => shot(t, '/plans/g1', 'week', plans: [
        plan('g1', generated: true, active: true, cycleStart: '2026-12-15', title: ar ? 'خطة الأسبوع' : 'Week plan', meals: [
          for (var d = 1; d <= 7; d++) ..._day(ar, day: d, estimate: true),
        ]),
      ]));

  testWidgets('today', (t) async {
    final tracking = FakeTracking(
      dash: Dashboard(
        weightKg: 85,
        weightSource: 'profile',
        targetWeightKg: 78,
        targets: const Nutrients(calories: 1600, proteinG: 110, carbsG: 170, fatG: 52),
        targetFromPlan: true,
        targetIsEstimate: false,
        planned: const Totals(calories: 1600, proteinG: 110, carbsG: 170, fatG: 52),
        consumed: const Totals(calories: 580, proteinG: 34, carbsG: 72, fatG: 17),
        remainingCalories: 1020,
        waterMl: 1250,
        waterGoalMl: 2800,
        plannedMeals: 4,
        eatenPlanned: 2,
        eaten: 2,
        skipped: 0,
        later: 0,
        upcoming: (id: 'l', name: ar ? 'الغداء' : 'Lunch', time: '14:00'),
        latestBody: null,
      ),
    );
    for (final (id, name, kcal) in [('b', ar ? 'الفطور' : 'Breakfast', 420.0), ('s', ar ? 'وجبة خفيفة' : 'Snack', 160.0)]) {
      tracking.logs.add(MealLog(
        id: 'log$id', date: fixedDay, status: LogStatus.eaten, planMealId: id, name: name, time: null, choices: const [],
        items: [LogItem(name: name, nutrients: Nutrients(calories: kcal), basis: 'plan')], totals: Totals(calories: kcal),
      ));
    }
    await shot(t, '/home', 'today', tracking: tracking, plans: [plan('a1', active: true, title: title, meals: _day(ar))]);
  });
}
