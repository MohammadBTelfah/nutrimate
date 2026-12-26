import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/app/app.dart';
import 'package:nutrimate/app/intro.dart';
import 'package:nutrimate/core/locale/locale_controller.dart';
import 'package:nutrimate/features/ai_assistant/data/assistant_repository.dart';
import 'package:nutrimate/features/auth/data/supabase_auth_repository.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/body_composition/data/body_reports_repository.dart';
import 'package:nutrimate/features/fasting/data/fasting_repository.dart';
import 'package:nutrimate/features/fasting/domain/fast.dart';
import 'package:nutrimate/features/nutrition_plans/data/plan_file_picker.dart';
import 'package:nutrimate/features/nutrition_plans/data/plans_repository.dart';
import 'package:nutrimate/features/profile/data/profile_repository.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/features/measurements/data/measurements_repository.dart';
import 'package:nutrimate/features/measurements/domain/measurement.dart';
import 'package:nutrimate/features/reminders/data/notifier.dart';
import 'package:nutrimate/features/tracking/data/tracking_repository.dart';
import 'package:nutrimate/features/tracking/domain/tracking.dart';
import 'package:nutrimate/features/tracking/presentation/tracking_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuth implements AuthRepository {
  FakeAuth(this.stage);
  AuthStage stage;
  Object? signInError;
  final _ctrl = StreamController<AuthStage>.broadcast();
  final calls = <String>[];

  void emit(AuthStage s) {
    stage = s;
    _ctrl.add(s);
  }

  @override
  Stream<AuthStage> stages() async* {
    yield stage;
    yield* _ctrl.stream;
  }

  @override
  String? get currentUserId => stage == AuthStage.signedIn ? 'u1' : null;
  @override
  String? get currentEmail => null;
  @override
  Future<String?> accessToken() async => 'token';

  @override
  Future<void> signIn({required String email, required String password}) async {
    calls.add('signIn:$email');
    if (signInError != null) throw signInError!;
    emit(AuthStage.signedIn);
  }

  @override
  Future<SignUpResult> signUp({required String email, required String password}) async {
    calls.add('signUp:$email');
    return const SignUpResult(needsEmailConfirmation: true);
  }

  @override
  Future<void> confirmPassword(String password) async {
    calls.add('confirm:$password');
    if (signInError != null) throw signInError!;
    emit(AuthStage.signedIn);
  }

  @override
  Future<void> signOut() async => emit(AuthStage.signedOut);
  @override
  Future<void> sendPasswordReset(String email) async => calls.add('reset:$email');
  @override
  Future<void> updatePassword(String newPassword) async => emit(AuthStage.signedIn);
}

const sampleEstimates = HealthEstimates(
  ageYears: 30,
  bmi: 26.8,
  bmiCategory: BmiCategory.overweight,
  bmrKcal: 1780,
  tdeeKcal: 2759,
  calorieTargetKcal: 2260,
  macros: Macros(proteinG: 137, carbsG: 245, fatG: 63),
);

final sampleProfile = HealthProfile(
  fullName: 'Sami Haddad',
  dateOfBirth: DateTime(1996, 1, 1),
  gender: Gender.male,
  heightCm: 178,
  weightKg: 85,
  targetWeightKg: 78,
  activityLevel: ActivityLevel.moderate,
  goal: Goal.lose,
  sleepTime: const ClockTime(23, 0),
  wakeTime: const ClockTime(7, 0),
);

class FakeProfiles implements ProfileRepository {
  FakeProfiles({this.bundle, this.error});
  ProfileBundle? bundle;
  Object? error;
  HealthProfile? saved;

  @override
  Future<ProfileBundle?> fetch() async {
    if (error != null) throw error!;
    return bundle;
  }

  @override
  Future<ProfileBundle> save(HealthProfile profile) async {
    saved = profile;
    return bundle = ProfileBundle(profile, sampleEstimates);
  }
}

Future<Widget> buildApp({
  required FakeAuth auth,
  FakeProfiles? profiles,
  PlansRepository? plans,
  PlanFilePicker? picker,
  BodyReportsRepository? reports,
  TrackingRepository? tracking,
  MeasurementsRepository? measurements,
  FakeNotifier? notifier,
  AssistantRepository? assistant,
  FastingRepository? fasting,
  Map<String, Object> prefs = const {},
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      sharedPrefsProvider.overrideWithValue(sp),
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(profiles ?? FakeProfiles()),
      if (plans != null) plansRepositoryProvider.overrideWithValue(plans),
      if (picker != null) planFilePickerProvider.overrideWithValue(picker),
      if (reports != null) bodyReportsRepositoryProvider.overrideWithValue(reports),
      trackingRepositoryProvider.overrideWithValue(tracking ?? FakeTracking()),
      clockProvider.overrideWithValue(() => fixedNow),
      introDurationProvider.overrideWithValue(Duration.zero),
      measurementsRepositoryProvider.overrideWithValue(measurements ?? FakeMeasurements()),
      notifierProvider.overrideWithValue(notifier ?? FakeNotifier()),
      if (assistant != null) assistantRepositoryProvider.overrideWithValue(assistant),
      fastingRepositoryProvider.overrideWithValue(fasting ?? FakeFasting()),
      ...overrides,
    ],
    child: const NutriMateApp(),
  );
}

final fixedNow = DateTime(2026, 12, 17, 12, 0);
const fixedDay = '2026-12-17';

const emptyDashboard = Dashboard(
  weightKg: 85,
  weightSource: 'profile',
  targetWeightKg: 78,
  targets: null,
  planned: null,
  consumed: Totals(),
  remainingCalories: 2260,
  waterMl: 0,
  waterGoalMl: null,
  plannedMeals: 0,
  eatenPlanned: 0,
  eaten: 0,
  skipped: 0,
  later: 0,
  upcoming: null,
  latestBody: null,
);

/// In-memory tracking API. Computes values like the server for food items.
class FakeTracking implements TrackingRepository {
  FakeTracking({this.dash = emptyDashboard, List<Food>? foods}) : foods = foods ?? [];
  Dashboard dash;
  final List<Food> foods;
  final logs = <MealLog>[];
  final drafts = <LogDraft>[];
  final saved = <SavedMeal>[];
  final waterEntries = <WaterEntry>[];
  int? goal;
  final calls = <String>[];
  var _id = 0;

  Adherence adh = const Adherence(days: [], onPlanDays: 0, countedDays: 0, streak: 0);

  @override
  Future<Adherence> adherence(String date) async => adh;

  @override
  Future<Dashboard> dashboard(String date, String time) async {
    calls.add('dashboard:$date:$time');
    return dash;
  }

  @override
  Future<DayLogs> day(String date) async => DayLogs(
        date: date,
        logs: logs.where((l) => l.date == date).toList(),
        consumed: Totals.sum(logs.where((l) => l.status == LogStatus.eaten).expand((l) => l.items.map((i) => i.nutrients))),
      );

  @override
  Future<MealLog> saveLog(LogDraft d) async {
    drafts.add(d);
    if (d.planMealId != null) logs.removeWhere((l) => l.planMealId == d.planMealId && l.date == d.date);
    final items = d.status != LogStatus.eaten ? const <LogItem>[] : d.asPlanned
        ? [LogItem(name: d.name, nutrients: const Nutrients(calories: 400), basis: 'plan')]
        : d.items;
    final log = MealLog(
      id: 'log${_id++}',
      date: d.date,
      status: d.status,
      planMealId: d.planMealId,
      name: d.name,
      time: d.time,
      items: items,
      choices: d.asPlanned ? d.choices : const [],
      totals: Totals.sum(items.map((i) => i.nutrients)),
    );
    logs.add(log);
    return log;
  }

  @override
  Future<void> deleteLog(String id) async => logs.removeWhere((l) => l.id == id);

  @override
  Future<List<Food>> searchFoods(String query) async {
    calls.add('search:$query');
    return foods.where((f) => query.isEmpty || f.nameEn.toLowerCase().contains(query.toLowerCase()) || f.nameAr.contains(query)).toList();
  }

  @override
  Future<Food> createFood({
    required String name,
    required double servingAmount,
    required String servingUnit,
    required Nutrients nutrients,
    String? source,
  }) async {
    final f = Food(
      id: 'custom${_id++}',
      nameEn: name,
      nameAr: name,
      servingAmount: servingAmount,
      servingUnit: servingUnit,
      nutrients: nutrients,
      source: source ?? 'USER_ENTERED',
      verified: false,
      custom: true,
    );
    foods.add(f);
    return f;
  }

  @override
  Future<List<SavedMeal>> savedMeals() async => saved;

  @override
  Future<SavedMeal> createSavedMeal(String name, List<LogItem> items) async {
    final m = SavedMeal(id: 'saved${_id++}', name: name, items: items);
    saved.add(m);
    return m;
  }

  @override
  Future<void> deleteSavedMeal(String id) async => saved.removeWhere((m) => m.id == id);

  /// Goal the server would suggest from the profile weight when the user set none.
  int? autoGoal;

  WaterDay _day(String date) => WaterDay(
        date: date,
        totalMl: waterEntries.fold(0, (s, e) => s + e.ml),
        goalMl: goal ?? autoGoal,
        goalIsAuto: goal == null && autoGoal != null,
        entries: [...waterEntries],
      );

  @override
  Future<WaterDay> water(String date) async => _day(date);

  @override
  Future<WaterDay> addWater(String date, int ml) async {
    waterEntries.add(WaterEntry('w${_id++}', ml, fixedNow));
    return _day(date);
  }

  @override
  Future<WaterDay> deleteWater(String id) async {
    waterEntries.removeWhere((e) => e.id == id);
    return _day(fixedDay);
  }

  @override
  Future<void> setWaterGoal(int? goalMl) async => goal = goalMl;

  @override
  Future<WaterHistory> waterHistory(String from, String to) async {
    calls.add('history:$from:$to');
    return WaterHistory(goalMl: goal, days: [(to, waterEntries.fold(0, (s, e) => s + e.ml))]);
  }
}

/// In-memory measurements API: stores canonical values; series filters by type and from.
class FakeMeasurements implements MeasurementsRepository {
  FakeMeasurements({this.reportPoints = const [], this.target});
  final List<SeriesPoint> reportPoints;
  final double? target;
  final created = <NewMeasurement>[];
  final entries = <(String type, SeriesPoint p)>[];
  final calls = <String>[];
  var _id = 0;

  @override
  Future<Series> series(String metric, String? from) async {
    calls.add('$metric:$from');
    final def = metricDef(metric);
    final pts = [
      ...entries.where((e) => e.$1 == metric).map((e) => e.$2),
      if (metric == 'weight') ...reportPoints,
    ].where((p) => from == null || !p.date.isBefore(DateTime.parse(from))).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    WeightProgress? progress;
    final t = metric == 'weight' ? target : null;
    if (t != null && pts.isNotEmpty) {
      final start = pts.first.value, cur = pts.last.value;
      progress = WeightProgress(
        start: start,
        current: cur,
        target: t,
        toGoKg: cur - t,
        percent: start == t ? null : ((start - cur) / (start - t) * 100).round(),
      );
    }
    return Series(metric: metric, unit: def.unit, points: pts, target: t, progress: progress);
  }

  @override
  Future<void> create(NewMeasurement m) async {
    created.add(m);
    final v = switch (m.unit) { 'lb' => m.value * 0.45359237, 'in' => m.value * 2.54, _ => m.value };
    entries.add((m.type, SeriesPoint(date: DateTime.parse(m.date), value: (v * 100).round() / 100, source: m.source, id: 'e${_id++}', note: m.note)));
  }

  @override
  Future<void> delete(String id) async => entries.removeWhere((e) => e.$2.id == id);
}

/// Records scheduled reminders instead of talking to the OS.
class FakeNotifier implements ReminderNotifier {
  FakeNotifier({this.allowed = true});
  bool allowed;
  bool asked = false;
  final scheduled = <int, ({DateTime at, String title, String body, String route})>{};
  final tapCtrl = StreamController<String>.broadcast();
  String? launchRoute;

  @override
  Future<bool> ensurePermission() async {
    asked = true;
    return allowed;
  }

  @override
  Future<bool> enabled() async => allowed && asked;

  @override
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String channel,
    required String channelName,
    required String title,
    required String body,
    required String route,
  }) async =>
      scheduled[id] = (at: at, title: title, body: body, route: route);

  @override
  Future<List<int>> pendingIds() async => scheduled.keys.toList();

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

  @override
  Future<void> cancelAll() async => scheduled.clear();

  @override
  Stream<String> get taps => tapCtrl.stream;

  @override
  String? takeLaunchRoute() {
    final r = launchRoute;
    launchRoute = null;
    return r;
  }
}

class FakeFasting implements FastingRepository {
  Fast? current;
  final history = <Fast>[];
  int? startedTarget;

  @override
  Future<FastingState> state() async => FastingState(current: current, history: List.of(history));

  @override
  Future<Fast> start(int targetHours, {DateTime? startedAt}) async {
    startedTarget = targetHours;
    return current = Fast(id: 'f1', startedAt: startedAt ?? fixedNow, targetHours: targetHours);
  }

  @override
  Future<Fast> end(String id) async {
    final f = Fast(id: id, startedAt: current!.startedAt, targetHours: current!.targetHours, endedAt: fixedNow);
    current = null;
    history.insert(0, f);
    return f;
  }

  @override
  Future<void> delete(String id) async => history.removeWhere((f) => f.id == id);
}

