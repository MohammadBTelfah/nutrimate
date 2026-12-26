import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/core/network/offline.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/nutrition_plans/domain/nutrition_plan.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/features/progress_photos/data/progress_photos_repository.dart';
import 'package:nutrimate/features/reminders/domain/reminders.dart';
import 'package:nutrimate/features/tracking/data/tracking_repository.dart';
import 'package:nutrimate/features/tracking/domain/tracking.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_test.dart' show tall;
import 'assistant_test.dart' show FakeAssistant;
import 'fakes.dart';
import 'plans_test.dart' show FakePlans, plan;
import 'tracking_test.dart' show tapKey;

const _altMeals = [
  PlanMeal(id: 'b', name: 'Breakfast', time: '08:00', calories: 400, items: [
    PlanItem(name: 'Tea or Coffee'),
    PlanItem(name: 'Labneh', quantity: 2, unit: 'tbsp'),
  ]),
];

Future<void> _open(WidgetTester tester, {FakeTracking? tracking, FakePlans? plans, FakeAssistant? assistant, List<Override> overrides = const []}) async {
  tall(tester);
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    plans: plans ?? FakePlans([]),
    tracking: tracking,
    assistant: assistant,
    prefs: {'app_locale': 'en'},
    overrides: overrides,
  ));
  await tester.pumpAndSettle();
}

/// Serves canned responses, or fails like a phone with no connection.
class _Adapter implements HttpClientAdapter {
  bool online = true;
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    requests.add('${o.method} ${o.uri.path}');
    if (!online) throw DioException.connectionError(requestOptions: o, reason: 'offline');
    final data = switch (o.path) {
      '/meal-logs' when o.method == 'GET' => {'date': '2026-12-17', 'logs': [], 'consumed': {}},
      '/water' when o.method == 'GET' => {'date': '2026-12-17', 'totalMl': 250, 'goalMl': 2800, 'entries': []},
      '/dashboard' => {
          'weight': {}, 'targets': {'calories': 2000}, 'planned': null, 'remainingCalories': 1900,
          'consumed': {'calories': 100, 'proteinG': 5, 'carbsG': 0, 'fatG': 0, 'incompleteItems': 0},
          'water': {'totalMl': 250, 'goalMl': 2800},
          'meals': {'planned': 3, 'eaten': 1, 'eatenPlanned': 0, 'skipped': 0, 'later': 0},
          'upcomingMeal': {'id': 'b', 'name': 'Breakfast', 'time': '12:30'},
          'latestBody': null,
        },
      _ => {'ok': true},
    };
    return ResponseBody.fromString(jsonEncode(data), 200, headers: {'content-type': ['application/json']});
  }

  @override
  void close({bool force = false}) {}
}

class _FakePhotos implements ProgressPhotosRepository {
  final items = <ProgressPhoto>[
    (id: 'p2', date: '2026-12-14', url: 'https://example.test/2.jpg'),
    (id: 'p1', date: '2026-11-30', url: 'https://example.test/1.jpg'),
  ];

  @override
  Future<List<ProgressPhoto>> list() async => [...items];

  @override
  Future<ProgressPhoto> upload(Uint8List bytes, String filename, String date) async => throw UnimplementedError();

  @override
  Future<void> delete(String id) async => items.removeWhere((p) => p.id == id);
}

void main() {
  group('alternatives in plan items', () {
    test('splits "or", Arabic "أو" and a spaced slash; leaves amounts alone', () {
      expect(const PlanItem(name: 'Tea or Coffee').alternatives, ['Tea', 'Coffee']);
      expect(const PlanItem(name: 'شاي أو قهوة').alternatives, ['شاي', 'قهوة']);
      expect(const PlanItem(name: 'Rice / Bulgur').alternatives, ['Rice', 'Bulgur']);
      expect(const PlanItem(name: '1/2 cup oats').alternatives, isNull);
      expect(const PlanItem(name: 'Orange').alternatives, isNull);
    });

    testWidgets('"ate as planned" asks which option and keeps it on the record', (tester) async {
      final tracking = FakeTracking();
      await _open(tester, tracking: tracking, plans: FakePlans([plan('p1', active: true, meals: _altMeals)]));
      await tapKey(tester, 'openSchedule');
      await tapKey(tester, 'ate_b');
      expect(find.byKey(const Key('choicesSheet')), findsOneWidget);
      await tapKey(tester, 'choice_0_Coffee');
      await tapKey(tester, 'saveChoices');
      expect(tracking.drafts.last.toJson(), allOf(containsPair('asPlanned', true), containsPair('choices', ['Coffee'])));
      expect(find.text('Had: Coffee'), findsOneWidget);
    });
  });

  group('weekly check-in reminders', () {
    test('InBody reminder on the chosen day, plan reminder 3 hours later, inside the rebuilt id range', () {
      final list = planReminders(
        settings: const ReminderSettings(weeklyEnabled: true, weeklyDay: DateTime.saturday, weeklyTime: '10:00'),
        mealsOn: (_) => const [],
        recordedToday: const {},
        waterGoalReachedToday: false,
        now: DateTime(2026, 12, 17, 12), // a Thursday
      );
      expect(list.map((r) => (r.kind, r.at, r.id)), [
        (ReminderKind.checkIn, DateTime(2026, 12, 19, 10), weeklyIdBase),
        (ReminderKind.newPlan, DateTime(2026, 12, 19, 13), weeklyIdBase + 1),
      ]);
      expect(list.every((r) => r.id >= mealIdBase && r.id < laterIdBase), isTrue);
    });

    test('late check-in caps the plan reminder at 23:00; settings survive a round trip', () {
      final list = planReminders(
        settings: const ReminderSettings(weeklyEnabled: true, weeklyDay: DateTime.thursday, weeklyTime: '21:30'),
        mealsOn: (_) => const [],
        recordedToday: const {},
        waterGoalReachedToday: false,
        now: DateTime(2026, 12, 17, 12),
      );
      expect(list.last.at, DateTime(2026, 12, 17, 23));
      final s = ReminderSettings.decode(const ReminderSettings(weeklyEnabled: true, weeklyDay: 2, weeklyTime: '08:15').encode());
      expect((s.weeklyEnabled, s.weeklyDay, s.weeklyTime), (true, 2, '08:15'));
      expect(ReminderSettings.decode('{"weeklyDay": 9}').weeklyDay, DateTime.saturday);
    });
  });

  testWidgets('home shows the week on plan and the streak', (tester) async {
    final tracking = FakeTracking()
      ..adh = Adherence(
        days: [
          for (var i = 0; i < 7; i++)
            (date: '2026-12-${11 + i}', planned: 5, eaten: i < 2 ? 0 : 5, ratio: i < 2 ? 0.0 : 1.0, onPlan: i >= 2),
        ],
        onPlanDays: 5,
        countedDays: 7,
        percent: 71,
        streak: 5,
      );
    await _open(tester, tracking: tracking);
    expect(find.byKey(const Key('adherenceCard')), findsOneWidget);
    expect(find.text('On plan 5 of 7 days · 71% of planned meals'), findsOneWidget);
    expect(find.text('5 days'), findsOneWidget);
  });

  testWidgets('food swap: pick a food, see AI-estimate options, add one to today', (tester) async {
    final tracking = FakeTracking();
    final assistant = FakeAssistant();
    await _open(tester, tracking: tracking, assistant: assistant, plans: FakePlans([plan('p1', active: true, meals: _altMeals)]));
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'swap_b');
    await tapKey(tester, 'swapItem_1');
    expect(assistant.swaps, ['Labneh']);
    expect(find.textContaining('(AI estimate)'), findsWidgets);
    await tapKey(tester, 'swapAdd_0');
    final d = tracking.drafts.last;
    expect((d.planMealId, d.name, d.items.single.basis, d.items.single.nutrients.calories), (null, 'Swap: Eggs', 'estimate', 140));
  });

  testWidgets('progress photos: first vs latest, delete asks first', (tester) async {
    final photos = _FakePhotos();
    await _open(tester, overrides: [progressPhotosRepositoryProvider.overrideWithValue(photos)]);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_photos');
    expect(find.byKey(const Key('photoCompare')), findsOneWidget);
    expect(find.text('All photos (2)'), findsOneWidget);
    await tapKey(tester, 'photo_p1');
    await tapKey(tester, 'deletePhoto');
    await tapKey(tester, 'confirmDeletePhoto');
    expect(photos.items.map((p) => p.id), ['p2']);
  });

  testWidgets('appearance cycles: phone → light → dark, and is remembered', (tester) async {
    await _open(tester);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_theme');
    expect(find.text('Light'), findsOneWidget);
    await tapKey(tester, 'nav_theme');
    expect(find.text('Dark'), findsOneWidget);
    expect(Theme.of(tester.element(find.byKey(const Key('nav_theme')))).brightness, Brightness.dark);
    expect((await SharedPreferences.getInstance()).getString('theme_mode'), 'dark');
  });

  group('offline', () {
    late _Adapter adapter;
    late OfflineStore store;
    late Dio dio;
    final replayed = <Map<String, dynamic>>[];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = OfflineStore(await SharedPreferences.getInstance());
      adapter = _Adapter();
      replayed.clear();
      dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(OfflineInterceptor(store, (r) async => replayed.add(r)));
    });

    test('a read seen online is served from the saved copy offline', () async {
      await dio.get<dynamic>('/water', queryParameters: {'date': '2026-12-17'});
      adapter.online = false;
      final r = await dio.get<dynamic>('/water', queryParameters: {'date': '2026-12-17'});
      expect(r.data['totalMl'], 250);
      expect(r.headers.value('x-offline'), '1');
      expect(store.offline.value, isTrue);
      await expectLater(dio.get<dynamic>('/plans/active'), throwsA(isA<DioException>()));
    });

    test('offline logs are queued, shown at once, and sent when the connection is back', () async {
      await dio.get<dynamic>('/water', queryParameters: {'date': '2026-12-17'});
      await dio.get<dynamic>('/meal-logs', queryParameters: {'date': '2026-12-17'});
      adapter.online = false;

      final water = await dio.post<dynamic>('/water', data: {'date': '2026-12-17', 'ml': 500});
      expect(water.data['totalMl'], 750);
      final log = await dio.post<dynamic>('/meal-logs', data: {'date': '2026-12-17', 'status': 'eaten', 'planMealId': 'b', 'asPlanned': true, 'name': 'Breakfast'});
      expect(MealLog.fromJson(log.data as Map<String, dynamic>).status, LogStatus.eaten);
      expect(store.pending.value, 2);
      final day = await dio.get<dynamic>('/meal-logs', queryParameters: {'date': '2026-12-17'});
      expect(DayLogs.fromJson(day.data as Map<String, dynamic>).forPlanMeal('b'), isNotNull);

      adapter.online = true;
      await dio.get<dynamic>('/dashboard');
      await Future<void>.delayed(Duration.zero);
      expect(replayed.map((r) => r['path']), ['/water', '/meal-logs']);
      expect(store.pending.value, 0);
      expect(store.synced.value, 1);
    });

    test('meals logged offline show their calories at once; the server still gets only what it expects', () async {
      final repo = ApiTrackingRepository(dio);
      await repo.day('2026-12-17');
      adapter.online = false;

      final log = await repo.saveLog(const LogDraft(date: '2026-12-17', status: LogStatus.eaten, name: 'Snack', items: [
        LogItem(foodId: 'f1', name: 'Apple', amount: 100, unit: 'g', nutrients: Nutrients(calories: 52, proteinG: 0.3, carbsG: 14, fatG: 0.2)),
      ]));
      expect((log.totals.calories, log.totals.incompleteItems), (52, 0));
      await repo.saveLog(const LogDraft(date: '2026-12-17', status: LogStatus.eaten, planMealId: 'b', asPlanned: true, name: 'Breakfast', items: [
        LogItem(name: 'Breakfast', nutrients: Nutrients(calories: 400), basis: 'plan'),
      ]));
      await repo.saveLog(const LogDraft(date: '2026-12-17', status: LogStatus.skipped, planMealId: 'l', name: 'Lunch'));

      final day = await repo.day('2026-12-17');
      expect((day.consumed.calories, day.consumed.incompleteItems), (452, 1));
      expect(store.queued[0]['data']['items'], [{'foodId': 'f1', 'name': 'Apple', 'amount': 100.0}]);
      expect((store.queued[1]['data'] as Map).containsKey('items'), isFalse);
    });

    test('the home screen counts what was recorded offline, also minutes later', () async {
      final repo = ApiTrackingRepository(dio);
      await repo.dashboard('2026-12-17', '12:00');
      await repo.day('2026-12-17');
      adapter.online = false;

      await repo.addWater('2026-12-17', 500);
      LogDraft breakfast(LogStatus s, double kcal) => LogDraft(date: '2026-12-17', status: s, planMealId: 'b', name: 'Breakfast', items: [
            LogItem(name: 'Eggs', nutrients: Nutrients(calories: kcal, proteinG: 12.2, carbsG: 1, fatG: 10)),
          ]);
      await repo.saveLog(breakfast(LogStatus.eaten, 400));
      var d = await repo.dashboard('2026-12-17', '12:07');
      expect((d.consumed.calories, d.consumed.proteinG, d.remainingCalories, d.waterMl), (500, 17.2, 1500, 750));
      expect((d.eaten, d.eatenPlanned, d.upcoming), (2, 1, null));

      // Recording the same planned meal again replaces it.
      await repo.saveLog(breakfast(LogStatus.eaten, 300));
      d = await repo.dashboard('2026-12-17', '12:08');
      expect((d.consumed.calories, d.consumed.proteinG, d.remainingCalories, d.eaten, d.eatenPlanned), (400, 17.2, 1600, 2, 1));
      await repo.saveLog(breakfast(LogStatus.skipped, 0));
      d = await repo.dashboard('2026-12-17', '12:09');
      expect((d.consumed.calories, d.remainingCalories, d.eaten, d.eatenPlanned, d.skipped), (100, 1900, 1, 0, 1));
    });

    test('sign-out clears saved copies and the queue', () async {
      await dio.get<dynamic>('/water', queryParameters: {'date': '2026-12-17'});
      adapter.online = false;
      await dio.post<dynamic>('/water', data: {'date': '2026-12-17', 'ml': 250});
      await store.clear();
      expect(store.pending.value, 0);
      await expectLater(dio.get<dynamic>('/water', queryParameters: {'date': '2026-12-17'}), throwsA(isA<DioException>()));
    });
  });

  testWidgets('water shows the goal suggested from weight', (tester) async {
    await _open(tester, tracking: FakeTracking()..autoGoal = 2800);
    await tapKey(tester, 'tab_water');
    expect(find.text('Goal 2,800 ml · suggested from your weight (35 ml per kg)'), findsOneWidget);
    expect(find.byKey(const Key('clearGoal')), findsNothing);
  });
}
