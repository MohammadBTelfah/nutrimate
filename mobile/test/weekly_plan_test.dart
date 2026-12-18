import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/nutrition_plans/domain/nutrition_plan.dart';

import 'plans_test.dart' show FakePlans, openHome, plan;
import 'tracking_test.dart' show tapKey;

NutritionPlan weekly({String start = '2026-12-16'}) => plan(
      'w1',
      active: true,
      cycleStart: start,
      meals: const [
        PlanMeal(id: 'b1', name: 'Breakfast', day: 1, time: '08:00', scheduledTime: '09:00', items: [PlanItem(name: 'Milk')]),
        PlanMeal(id: 'l1', name: 'Lunch', day: 1, time: '13:00', items: [PlanItem(name: 'Rice')]),
        PlanMeal(id: 'b2', name: 'Breakfast', day: 2, time: '08:00', scheduledTime: '09:00', items: [PlanItem(name: 'Eggs')]),
        PlanMeal(id: 'n0', name: 'Fruit', time: '07:30', items: [PlanItem(name: 'Apple')]),
      ],
    );

void main() {
  group('domain', () {
    test("the plan's day repeats from the start date", () {
      final p = weekly();
      expect(p.cycleDays, 2);
      expect([p.dayOn('2026-12-16'), p.dayOn('2026-12-17'), p.dayOn('2026-12-18'), p.dayOn('2026-12-15')], [1, 2, 1, 2]);
      expect(NutritionPlan.startFor('2026-12-17', 2), '2026-12-16');
      expect(NutritionPlan.startFor('2027-01-01', 7), '2026-12-26');
    });

    test("a day's schedule has that day's meals and the every-day ones, by time", () {
      expect(weekly().scheduleFor(2).map((m) => m.id), ['n0', 'b2']);
      expect(weekly().scheduleFor(1).map((m) => m.id), ['n0', 'b1', 'l1']);
      expect(const PlanMeal(name: 'x', day: 3).toJson()['day'], 3);
      expect(const PlanMeal(name: 'x').toJson().containsKey('day'), isFalse);
    });
  });

  testWidgets("schedule shows today's day; the user can say which day today is", (tester) async {
    final plans = FakePlans([weekly()]);
    await openHome(tester, plans);
    await tapKey(tester, 'openSchedule');

    expect(find.text('Day 2 of 2'), findsOneWidget);
    expect(find.byKey(const Key('schedule_b2')), findsOneWidget);
    expect(find.byKey(const Key('schedule_b1')), findsNothing);
    expect(find.byKey(const Key('schedule_n0')), findsOneWidget);

    await tapKey(tester, 'changeDay');
    await tapKey(tester, 'pickDay_1');
    expect(plans.cycleStart, '2026-12-17');
    expect(find.text('Day 1 of 2'), findsOneWidget);
    expect(find.byKey(const Key('schedule_b1')), findsOneWidget);
    expect(find.byKey(const Key('schedule_l1')), findsOneWidget);
  });

  testWidgets('a meal time is set once for that meal on every day', (tester) async {
    final plans = FakePlans([weekly()]);
    await openHome(tester, plans);
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'reset_b2');
    expect(plans.schedule, {'b1': null, 'b2': null});
    expect(find.text('Set for Breakfast on every day of the plan.'), findsOneWidget);
  });

  testWidgets('plan details: one tab per day, opening on today', (tester) async {
    final plans = FakePlans([weekly()]);
    await openHome(tester, plans);
    await tapKey(tester, 'openPlans');
    await tapKey(tester, 'plan_w1');

    expect(tester.widget<ChoiceChip>(find.byKey(const Key('day_2'))).selected, isTrue);
    expect(find.byKey(const Key('detailMeal_b2')), findsOneWidget);
    expect(find.byKey(const Key('detailMeal_b1')), findsNothing);

    await tapKey(tester, 'day_1');
    expect(find.byKey(const Key('detailMeal_b1')), findsOneWidget);
    expect(find.byKey(const Key('detailMeal_l1')), findsOneWidget);
    expect(find.byKey(const Key('detailMeal_b2')), findsNothing);
  });
}
