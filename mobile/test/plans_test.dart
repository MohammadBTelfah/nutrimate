import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/nutrition_plans/data/plan_file_picker.dart';
import 'package:nutrimate/features/nutrition_plans/data/plans_repository.dart';
import 'package:nutrimate/features/nutrition_plans/domain/nutrition_plan.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';

import 'package:nutrimate/l10n/app_localizations.dart';
import 'package:nutrimate/features/nutrition_plans/presentation/plan_widgets.dart';
import 'package:nutrimate/features/nutrition_plans/presentation/plans_screen.dart';
import 'app_test.dart' show tall;
import 'fakes.dart';

final _created = DateTime.utc(2026, 12, 1);

NutritionPlan plan(
  String id, {
  PlanStatus status = PlanStatus.confirmed,
  bool active = false,
  List<PlanMeal>? meals,
  List<PlanIssue> issues = const [],
  MacroTotals? totals,
  String? failureCode,
  String? title,
  String? cycleStart,
  bool generated = false,
}) =>
    NutritionPlan(
      generated: generated,
      cycleStart: cycleStart,
      id: id,
      title: title ?? 'Plan $id',
      status: status,
      isActive: active,
      meals: meals ??
          const [
            PlanMeal(id: 'm2', name: 'Lunch', time: '13:00', calories: 600, items: [PlanItem(name: 'Rice', quantity: 150, unit: 'g')]),
            PlanMeal(id: 'm1', name: 'Breakfast', time: '08:00', calories: 400, items: [PlanItem(name: 'Oats', quantity: 40, unit: 'g')]),
          ],
      issues: issues,
      dailyTotals: totals,
      failureCode: failureCode,
      canRetry: status == PlanStatus.failed,
      createdAt: _created,
    );

PlanSummary summary(NutritionPlan p) => PlanSummary(
      id: p.id,
      title: p.title,
      status: p.status,
      isActive: p.isActive,
      mealCount: p.meals.length,
      createdAt: p.createdAt,
    );

class FakePlans implements PlansRepository {
  FakePlans(List<NutritionPlan> initial) : plans = {for (final p in initial) p.id: p};
  final Map<String, NutritionPlan> plans;
  final calls = <String>[];
  PlanDraft? confirmed;
  bool? activated;
  Map<String, String?>? schedule;

  @override
  Future<List<PlanSummary>> list() async => [for (final p in plans.values) summary(p)];
  @override
  Future<NutritionPlan> get(String id) async => plans[id]!;
  @override
  Future<NutritionPlan?> active() async => plans.values.where((p) => p.isActive).firstOrNull;
  @override
  Future<NutritionPlan> upload(Uint8List bytes, String filename) async {
    calls.add('upload:$filename:${bytes.length}');
    return plans['up1'] = plan('up1', status: PlanStatus.extracting, meals: const []);
  }

  @override
  Future<NutritionPlan> retry(String id) async {
    calls.add('retry:$id');
    return plans[id] = plan(id, status: PlanStatus.extracting, meals: const []);
  }

  @override
  Future<NutritionPlan> confirm(String id, PlanDraft draft, {required bool activate}) async {
    confirmed = draft;
    activated = activate;
    return plans[id] = plan(id, title: draft.title, meals: draft.meals, active: activate);
  }

  String? generatedLang;
  @override
  Future<String> generate(String lang) async {
    generatedLang = lang;
    plans['gen'] = plan('gen', title: 'AI week', generated: true, meals: [
      for (var d = 1; d <= 7; d++)
        PlanMeal(id: 'g$d', name: 'Breakfast', day: d, time: '08:00', items: const [PlanItem(name: 'Labneh', quantity: 2, unit: 'tbsp')],
            estimate: const MacroTotals(calories: 450, proteinG: 25, carbsG: 50, fatG: 15)),
    ]);
    return 'gen';
  }

  String? activatedStart;
  final estimated = <String>[];
  @override
  Future<void> estimate(String id) async {
    estimated.add(id);
    final p = plans[id]!;
    plans[id] = NutritionPlan(
      id: p.id,
      title: p.title,
      status: p.status,
      isActive: p.isActive,
      createdAt: p.createdAt,
      cycleStart: p.cycleStart,
      estimatedAt: fixedNow,
      meals: [
        for (final m in p.meals)
          PlanMeal(id: m.id, name: m.name, day: m.day, time: m.time, items: m.items, calories: m.calories,
              estimate: m.calories == null ? const MacroTotals(calories: 450, proteinG: 25, carbsG: 50, fatG: 15) : null),
      ],
    );
  }

  @override
  Future<NutritionPlan> activate(String id, {String? startDay}) async {
    activatedStart = startDay;
    return plans[id] = plan(id, active: true);
  }
  @override
  Future<NutritionPlan> createManual(PlanDraft draft, {required bool activate}) async {
    confirmed = draft;
    activated = activate;
    calls.add('manual');
    return plans['typed'] = plan('typed', title: draft.title, meals: draft.meals, active: activate);
  }
  @override
  Future<NutritionPlan> updateSchedule(String id, Map<String, String?> times) async {
    schedule = times;
    return plans[id]!;
  }

  String? cycleStart;

  @override
  Future<NutritionPlan> updateCycle(String id, String start) async {
    cycleStart = start;
    final p = plans[id]!;
    return plans[id] = NutritionPlan(
      id: p.id, title: p.title, status: p.status, isActive: p.isActive, meals: p.meals,
      dailyTotals: p.dailyTotals, notes: p.notes, issues: p.issues, createdAt: p.createdAt, cycleStart: start,
    );
  }

  @override
  Future<void> delete(String id) async => plans.remove(id);
}

class FakePicker implements PlanFilePicker {
  @override
  Future<PickedFile?> pick(PlanFileSource source) async =>
      (bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d]), name: 'plan.pdf');
}

Future<void> openHome(WidgetTester tester, FakePlans plans, {String locale = 'en'}) async {
  tall(tester);
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    plans: plans,
    picker: FakePicker(),
    prefs: {'app_locale': locale},
  ));
  await tester.pumpAndSettle();
}

/// The "reading" screen shows an endless spinner, so pumpAndSettle would never return.
Future<void> settleWithSpinner(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Unmount so periodic timers (plan polling) are cancelled before the test ends.
Future<void> teardown(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  group('models', () {
    test('parses API JSON and orders the schedule by effective time', () {
      final p = NutritionPlan.fromJson({
        'id': 'p1',
        'title': 'A',
        'status': 'confirmed',
        'isActive': true,
        'meals': [
          {'id': 'a', 'name': 'Dinner', 'time': '19:00', 'scheduledTime': null, 'items': [], 'calories': 500},
          {'id': 'b', 'name': 'Snack', 'time': null, 'scheduledTime': null, 'items': []},
          {'id': 'c', 'name': 'Breakfast', 'time': '08:00', 'scheduledTime': '07:15', 'items': [
            {'name': 'Eggs', 'quantity': 2, 'unit': null, 'notes': null},
          ]},
        ],
        'dailyTotals': {'calories': 1800, 'proteinG': null, 'carbsG': null, 'fatG': null},
        'aiWarnings': [],
        'issues': [{'code': 'MISSING_TIME', 'mealIndex': 1, 'itemIndex': null, 'detail': null}],
        'failureCode': null,
        'canRetry': false,
        'createdAt': '2026-12-01T10:00:00.000Z',
      });
      expect(p.scheduleFor(1).map((m) => m.name), ['Breakfast', 'Dinner', 'Snack']);
      expect(p.meals[2].items.single.quantity, 2);
      expect(p.dailyTotals!.calories, 1800);
      expect(p.issues.single.mealIndex, 1);
    });

    test('meal totals are null unless every meal states the value', () {
      final s = MacroTotals.sumOf(const [PlanMeal(name: 'a', calories: 300), PlanMeal(name: 'b', calories: 200, proteinG: 10)]);
      expect(s.calories, 500);
      expect(s.proteinG, isNull);
    });

    test('draft JSON carries only reviewed fields', () {
      final json = const PlanDraft(
        title: 'T',
        meals: [PlanMeal(id: 'x', name: 'M', scheduledTime: '09:00', items: [PlanItem(name: 'F', quantity: 1)])],
      ).toJson(activate: true);
      final meal = (json['meals'] as List).single as Map;
      expect(meal.containsKey('id'), isFalse);
      expect(meal.containsKey('scheduledTime'), isFalse);
      expect(json['activate'], isTrue);
    });
  });

  testWidgets('upload from home opens the plan while it is being read', (tester) async {
    final plans = FakePlans([]);
    await openHome(tester, plans);

    await tester.tap(find.byKey(const Key('openPlans')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('noPlans')), findsOneWidget);

    await tester.tap(find.byKey(const Key('uploadPlan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pickFile')));
    await settleWithSpinner(tester);

    expect(plans.calls, ['upload:plan.pdf:5']);
    expect(find.byKey(const Key('extracting')), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('review shows flags and saves only the user-confirmed values', (tester) async {
    final draft = plan(
      'd1',
      status: PlanStatus.review,
      meals: const [
        PlanMeal(name: 'Snack', items: [PlanItem(name: 'Peanut butter', unit: 'g')]),
      ],
      issues: const [
        PlanIssue(code: 'MISSING_TIME', mealIndex: 0),
        PlanIssue(code: 'ALLERGY_CONFLICT', mealIndex: 0, itemIndex: 0, detail: 'peanut'),
      ],
    );
    final plans = FakePlans([draft]);
    await openHome(tester, plans);
    await tester.tap(find.byKey(const Key('openPlans')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan_d1')));
    await tester.pumpAndSettle();

    expect(find.textContaining('may contain peanut'), findsOneWidget);
    expect(find.text('Snack: no time written'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('planIssuesTile')));
    await tester.tap(find.byKey(const Key('planIssuesTile')));
    await tester.pumpAndSettle();
    expect(find.text('Snack: no time written'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('meal0Item0Qty')), '١٥');
    await tester.tap(find.byKey(const Key('confirmPlan')));
    await tester.pumpAndSettle();

    expect(plans.confirmed!.meals.single.items.single.quantity, 15);
    expect(plans.confirmed!.meals.single.items.single.unit, 'g');
    expect(plans.activated, isTrue);
    expect(find.text('Active'), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('manual entry saves a typed plan without any upload', (tester) async {
    final plans = FakePlans([]);
    await openHome(tester, plans);
    await tester.tap(find.byKey(const Key('openPlans')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('uploadPlan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('manualEntry')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('planTitle')), 'My plan');
    await tester.enterText(find.byKey(const Key('meal0Name')), 'Breakfast');
    await tester.enterText(find.byKey(const Key('meal0Item0Name')), 'Oats');
    await tester.enterText(find.byKey(const Key('meal0Item0Qty')), '40');
    await tester.tap(find.byKey(const Key('confirmPlan')));
    await tester.pumpAndSettle();

    expect(plans.calls, ['manual']);
    expect(plans.confirmed!.meals.single.items.single.quantity, 40);
    expect(find.text('Active'), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('review blocks invalid numbers', (tester) async {
    final plans = FakePlans([plan('d2', status: PlanStatus.review)]);
    await openHome(tester, plans);
    await tester.tap(find.byKey(const Key('openPlans')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan_d2')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('meal0Item0Qty')), 'abc');
    await tester.tap(find.byKey(const Key('confirmPlan')));
    await tester.pumpAndSettle();
    expect(plans.confirmed, isNull);
    await teardown(tester);
  });

  testWidgets('failed plan explains why and can be retried (Arabic)', (tester) async {
    final plans = FakePlans([plan('f1', status: PlanStatus.failed, failureCode: 'NOT_A_PLAN')]);
    await openHome(tester, plans, locale: 'ar');
    await tester.tap(find.byKey(const Key('openPlans')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan_f1')));
    await tester.pumpAndSettle();

    expect(find.text('لا يبدو أن هذا الملف خطة غذائية.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('retryExtraction')));
    await settleWithSpinner(tester);
    expect(plans.calls, ['retry:f1']);
    expect(find.byKey(const Key('extracting')), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('schedule lists the active plan by time and resets a custom time', (tester) async {
    final active = plan('a1', active: true, meals: const [
      PlanMeal(id: 'm2', name: 'Lunch', time: '13:00', items: []),
      PlanMeal(id: 'm1', name: 'Breakfast', time: '08:00', scheduledTime: '09:30', items: []),
    ]);
    final plans = FakePlans([active]);
    await openHome(tester, plans);
    await tester.tap(find.byKey(const Key('openSchedule')));
    await tester.pumpAndSettle();

    final breakfast = tester.getTopLeft(find.byKey(const Key('schedule_m1'))).dy;
    final lunch = tester.getTopLeft(find.byKey(const Key('schedule_m2'))).dy;
    expect(breakfast, lessThan(lunch));
    expect(find.text('Your time'), findsOneWidget);

    await tester.tap(find.byKey(const Key('reset_m1')));
    await tester.pumpAndSettle();
    expect(plans.schedule, {'m1': null});
  });

  testWidgets('schedule without an active plan points to plans', (tester) async {
    await openHome(tester, FakePlans([plan('c1')]));
    await tester.tap(find.byKey(const Key('openSchedule')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('noActivePlan')), findsOneWidget);
  });

  testWidgets('compare shows totals side by side with the difference', (tester) async {
    final plans = FakePlans([
      plan('c1', totals: const MacroTotals(calories: 1800)),
      plan('c2'), // no stated total: falls back to the sum of meals (1000)
    ]);
    await openHome(tester, plans);
    await tester.tap(find.byKey(const Key('openPlans')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('comparePlans')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('compareTable')), findsOneWidget);
    expect(find.text('1,800'), findsOneWidget);
    expect(find.text('1,000'), findsOneWidget);
    expect(find.text('-800'), findsOneWidget);
  });

testWidgets('plan flags: allergies stay open, other notes fold into one row', (tester) async {
  final p = plan('f1', issues: const [
    PlanIssue(code: 'ALLERGY_CONFLICT', mealIndex: 0, itemIndex: 0, detail: 'peanut'),
    PlanIssue(code: 'MISSING_QUANTITY', mealIndex: 0, itemIndex: 0),
    PlanIssue(code: 'MISSING_QUANTITY', mealIndex: 1, itemIndex: 0),
    PlanIssue(code: 'MISSING_TIME', mealIndex: 1),
  ]);
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: PlanFlags(plan: p))),
  ));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('planAllergies')), findsOneWidget);
  expect(find.textContaining('peanut'), findsOneWidget);
  expect(find.text('3 notes on this plan'), findsOneWidget);
  expect(find.text('2 foods without an amount · 1 meal without a time'), findsOneWidget);
  expect(find.text('Breakfast: no time written'), findsNothing);
  await tester.tap(find.byKey(const Key('planIssuesTile')));
  await tester.pumpAndSettle();
  expect(find.text('Breakfast: no time written'), findsOneWidget);
});

  testWidgets('generate card shows a spinner and steps while it works', (tester) async {
    Widget card(bool on) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: GenerateCard(busy: on, generating: on, onGenerate: () {})),
        );
    await tester.pumpWidget(card(false));
    expect(find.byKey(const Key('generateSpinner')), findsNothing);
    expect(find.text("Couldn't see your dietitian?"), findsOneWidget);

    await tester.pumpWidget(card(true));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('generateSpinner')), findsOneWidget);
    expect(find.text('Building your week…'), findsOneWidget);
    expect(find.text("Reading your dietitian's plan"), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Picking varied foods for the week'), findsOneWidget);

    await tester.pumpWidget(card(false));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('generateSpinner')), findsNothing);
  });
}
