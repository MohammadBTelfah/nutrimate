import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/body_composition/presentation/body_reports_screen.dart';
import 'package:nutrimate/features/nutrition_plans/presentation/plans_screen.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/features/reminders/data/notifier.dart';
import 'package:nutrimate/features/reminders/domain/reminders.dart';
import 'package:nutrimate/l10n/app_localizations_en.dart';

import 'app_test.dart' show tall;
import 'fakes.dart';
import 'plans_test.dart' show FakePlans, plan;
import 'tracking_test.dart' show tapKey;

final now = DateTime(2026, 12, 17, 12, 0);
const meals = <ReminderMeal>[(id: 'm1', name: 'Breakfast', time: '08:00'), (id: 'm2', name: 'Lunch', time: '13:00')];

List<PlannedReminder> run(ReminderSettings s, {Set<String> recorded = const {}, bool waterDone = false}) =>
    planReminders(settings: s, mealsOn: (_) => meals, recordedToday: recorded, waterGoalReachedToday: waterDone, now: now);

void main() {
  group('planning', () {
    test('meal reminders: 7 days, nothing in the past, lead time applied', () {
      final r = run(const ReminderSettings(mealsEnabled: true, mealLeadMinutes: 15));
      // Today only lunch is still ahead; then both meals for 6 more days.
      expect(r.length, 1 + 2 * 6);
      expect(r.first.at, DateTime(2026, 12, 17, 12, 45));
      expect(r.first.mealName, 'Lunch');
      expect(r.every((x) => x.at.isAfter(now)), isTrue);
      expect(r.map((x) => x.id).toSet().length, r.length);
    });

    test("a meal recorded today is skipped today only", () {
      final r = run(const ReminderSettings(mealsEnabled: true), recorded: {'m2'});
      expect(r.where((x) => x.at.day == 17), isEmpty);
      expect(r.where((x) => x.at.day == 18).length, 2);
    });

    test('water reminders stop for today once the goal is reached; quiet hours are respected', () {
      const s = ReminderSettings(waterEnabled: true, waterStart: '09:00', waterEnd: '21:00', waterEveryMinutes: 180);
      final today = run(s).where((x) => x.at.day == 17).map((x) => x.at.hour);
      expect(today, [15, 18, 21]);
      expect(run(s, waterDone: true).where((x) => x.at.day == 17), isEmpty);
      final quiet = run(s.copyWith(quietEnabled: true, quietStart: '20:00', quietEnd: '10:00'));
      expect(quiet.where((x) => x.at.day == 18).map((x) => x.at.hour), [12, 15, 18]);
    });

    test('quiet hours may cross midnight', () {
      const s = ReminderSettings(quietEnabled: true, quietStart: '22:00', quietEnd: '07:00');
      expect([inQuietHours(s, 23 * 60), inQuietHours(s, 6 * 60), inQuietHours(s, 7 * 60), inQuietHours(s, 12 * 60)], [true, true, false, false]);
    });

    test('the weekly pair can be set to any time of day', () {
      List<DateTime> at(String time) =>
          [for (final r in run(ReminderSettings(weeklyEnabled: true, weeklyDay: now.weekday, weeklyTime: time))) r.at];
      expect(at('14:00'), [DateTime(2026, 12, 17, 14), DateTime(2026, 12, 17, 17)]);
      expect(at('21:30'), [DateTime(2026, 12, 17, 21, 30), DateTime(2026, 12, 17, 23)]);
      expect(at('23:05'), [DateTime(2026, 12, 17, 23, 5), DateTime(2026, 12, 17, 23, 5)]);
    });

    test('stored settings are validated; bad values fall back to defaults', () {
      final s = ReminderSettings.decode('{"mealsEnabled":true,"mealLeadMinutes":7,"waterStart":"25:00","waterEveryMinutes":90}');
      expect((s.mealsEnabled, s.mealLeadMinutes, s.waterStart, s.waterEveryMinutes), (true, 0, '09:00', 90));
      expect(ReminderSettings.decode('not json').mealsEnabled, isFalse);
      final back = ReminderSettings.decode(s.encode());
      expect(back.toJson(), s.toJson());
    });
  });

  Future<FakeNotifier> open(WidgetTester tester, {bool allowed = true}) async {
    tall(tester);
    final notifier = FakeNotifier(allowed: allowed);
    await tester.pumpWidget(await buildApp(
      auth: FakeAuth(AuthStage.signedIn),
      profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
      plans: FakePlans([plan('p1', active: true)]),
      tracking: FakeTracking(),
      notifier: notifier,
      prefs: {'app_locale': 'en'},
    ));
    await tester.pumpAndSettle();
    return notifier;
  }

  testWidgets('turning on meal reminders asks permission and schedules from the active plan', (tester) async {
    final n = await open(tester);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_reminders');
    expect(n.scheduled, isEmpty);

    await tapKey(tester, 'mealReminders');
    expect(n.asked, isTrue);
    await tester.pumpAndSettle();
    expect(n.scheduled.length, 13);
    final first = n.scheduled.values.reduce((a, b) => a.at.isBefore(b.at) ? a : b);
    expect((first.title, first.route), ('Time for Lunch', '/schedule'));

    await tapKey(tester, 'lead_30');
    expect(n.scheduled.values.any((r) => r.at == DateTime(2026, 12, 17, 12, 30)), isTrue);

    await tapKey(tester, 'mealReminders');
    expect(n.scheduled, isEmpty);
  });

  testWidgets('tapping the text of a reminder turns it on and off', (tester) async {
    await open(tester);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_reminders');
    bool on() => tester.widget<Switch>(find.byKey(const Key('waterReminders'))).value;
    final label = find.text(AppLocalizationsEn().waterRemindersTitle);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(on(), isTrue);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(on(), isFalse);
  });

  testWidgets('denied permission keeps reminders off and says why', (tester) async {
    final n = await open(tester, allowed: false);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_reminders');
    await tapKey(tester, 'waterReminders');
    expect(n.scheduled, isEmpty);
    expect(find.textContaining("Notifications aren't allowed"), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(const Key('waterReminders'))).value, isFalse);
  });

  testWidgets('remind me later schedules one reminder; recording the meal cancels it', (tester) async {
    final n = await open(tester);
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'remindLater_m2');
    await tapKey(tester, 'laterIn_30');
    final id = laterIdFor('m2');
    expect(n.scheduled[id]?.at, DateTime(2026, 12, 17, 12, 30));
    expect(n.scheduled[id]?.title, 'Reminder: Lunch');
    expect(find.textContaining('Reminder set for'), findsOneWidget);

    await tapKey(tester, 'ate_m2');
    expect(n.scheduled.containsKey(id), isFalse);
  });

  testWidgets('tapping a reminder opens its screen', (tester) async {
    final n = await open(tester);
    n.tapCtrl.add('/water');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('waterTotal')), findsOneWidget);
  });

  for (final (route, screen) in [('/body', BodyReportsScreen), ('/plans', PlansScreen)]) {
    testWidgets('tapping a weekly reminder opens $route over the home screen', (tester) async {
      final n = await open(tester);
      n.tapCtrl.add(route);
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('waterTile')), findsOneWidget);
    });
  }

  testWidgets('every scheduled reminder has a screen that may be opened', (tester) async {
    final n = await open(tester);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_reminders');
    for (final k in ['mealReminders', 'waterReminders', 'weeklyReminders']) {
      await tapKey(tester, k);
    }
    final routes = {for (final r in n.scheduled.values) r.route};
    expect(routes, containsAll(['/schedule', '/water', '/body', '/plans']));
    expect(notificationRoutes, containsAll(routes));
  });
}
