/// Daily tracking models plus the same plain-arithmetic engine the API uses
/// (for live previews; the server recomputes and its numbers are what's saved).
library;

double? _d(Object? v) => (v as num?)?.toDouble();
double _r1(double v) => (v * 10).roundToDouble() / 10;

String localDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String localTime(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class Nutrients {
  const Nutrients({this.calories, this.proteinG, this.carbsG, this.fatG});
  final double? calories, proteinG, carbsG, fatG;

  bool get complete => calories != null && proteinG != null && carbsG != null && fatG != null;

  factory Nutrients.fromJson(Map<String, dynamic> j) =>
      Nutrients(calories: _d(j['calories']), proteinG: _d(j['proteinG']), carbsG: _d(j['carbsG']), fatG: _d(j['fatG']));

  Map<String, dynamic> toJson() => {
        if (calories != null) 'calories': calories,
        if (proteinG != null) 'proteinG': proteinG,
        if (carbsG != null) 'carbsG': carbsG,
        if (fatG != null) 'fatG': fatG,
      };

  /// Values per [servingAmount] scaled to [amount] (same unit).
  Nutrients scaled(double servingAmount, double amount) {
    double? s(double? v) => v == null ? null : _r1(v * amount / servingAmount);
    return Nutrients(calories: s(calories), proteinG: s(proteinG), carbsG: s(carbsG), fatG: s(fatG));
  }
}

class Totals {
  const Totals({this.calories = 0, this.proteinG = 0, this.carbsG = 0, this.fatG = 0, this.incompleteItems = 0});
  final double calories, proteinG, carbsG, fatG;

  /// Items with an unknown value: the total is then a lower bound.
  final int incompleteItems;

  factory Totals.fromJson(Map<String, dynamic> j) => Totals(
        calories: _d(j['calories']) ?? 0,
        proteinG: _d(j['proteinG']) ?? 0,
        carbsG: _d(j['carbsG']) ?? 0,
        fatG: _d(j['fatG']) ?? 0,
        incompleteItems: (j['incompleteItems'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() =>
      {'calories': calories, 'proteinG': proteinG, 'carbsG': carbsG, 'fatG': fatG, 'incompleteItems': incompleteItems};

  static Totals sum(Iterable<Nutrients> items) {
    double c = 0, p = 0, cb = 0, f = 0;
    var missing = 0;
    for (final i in items) {
      if (!i.complete) missing++;
      c += i.calories ?? 0;
      p += i.proteinG ?? 0;
      cb += i.carbsG ?? 0;
      f += i.fatG ?? 0;
    }
    return Totals(calories: _r1(c), proteinG: _r1(p), carbsG: _r1(cb), fatG: _r1(f), incompleteItems: missing);
  }
}

class Food {
  const Food({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.servingAmount,
    required this.servingUnit,
    required this.nutrients,
    required this.source,
    required this.verified,
    required this.custom,
  });
  final String id, nameEn, nameAr, servingUnit, source;
  final double servingAmount;
  final Nutrients nutrients;
  final bool verified, custom;

  String name(String languageCode) => languageCode == 'ar' ? nameAr : nameEn;

  factory Food.fromJson(Map<String, dynamic> j) => Food(
        id: j['id'] as String,
        nameEn: j['nameEn'] as String,
        nameAr: j['nameAr'] as String,
        servingAmount: _d(j['servingAmount'])!,
        servingUnit: j['servingUnit'] as String,
        nutrients: Nutrients.fromJson(j),
        source: j['source'] as String,
        verified: j['verified'] as bool? ?? false,
        custom: j['custom'] as bool? ?? false,
      );
}

const servingUnits = ['g', 'ml', 'piece', 'tbsp', 'tsp', 'cup', 'slice', 'serving'];

/// One food in a log or saved meal. [basis] says where its numbers come from.
class LogItem {
  const LogItem({this.foodId, required this.name, this.amount, this.unit, this.nutrients = const Nutrients(), this.basis = 'user'});
  final String? foodId;
  final String name;
  final double? amount;
  final String? unit;
  final Nutrients nutrients;
  final String basis;

  factory LogItem.fromJson(Map<String, dynamic> j) => LogItem(
        foodId: j['foodId'] as String?,
        name: j['name'] as String,
        amount: _d(j['amount']),
        unit: j['unit'] as String?,
        nutrients: Nutrients.fromJson(j),
        basis: j['basis'] as String? ?? 'user',
      );

  /// A food item sends only its id and amount: the server computes the values.
  Map<String, dynamic> toJson() => foodId != null
      ? {'foodId': foodId, 'name': name, 'amount': amount}
      : {
          'name': name,
          if (amount != null) 'amount': amount,
          if (unit != null) 'unit': unit,
          ...nutrients.toJson(),
          if (basis == 'estimate') 'basis': 'estimate',
        };

  /// The item with the values known here, to show until the server has computed them.
  Map<String, dynamic> toLocalJson() =>
      {'foodId': foodId, 'name': name, 'amount': amount, 'unit': unit, ...nutrients.toJson(), 'basis': basis};
}

enum LogStatus { eaten, skipped, later }

class MealLog {
  const MealLog({
    required this.id,
    required this.date,
    required this.status,
    this.planMealId,
    required this.name,
    this.time,
    this.items = const [],
    this.notes,
    this.choices = const [],
    this.totals = const Totals(),
  });
  final String id, date, name;
  final LogStatus status;
  final String? planMealId, time, notes;
  final List<LogItem> items;

  /// Alternatives picked for plan items such as "tea or coffee".
  final List<String> choices;
  final Totals totals;

  factory MealLog.fromJson(Map<String, dynamic> j) => MealLog(
        id: j['id'] as String,
        date: j['date'] as String,
        status: LogStatus.values.byName(j['status'] as String),
        planMealId: j['planMealId'] as String?,
        name: j['name'] as String,
        time: j['time'] as String?,
        items: [for (final i in (j['items'] as List? ?? [])) LogItem.fromJson(i as Map<String, dynamic>)],
        notes: j['notes'] as String?,
        choices: [for (final c in (j['choices'] as List? ?? [])) c as String],
        totals: Totals.fromJson(j['totals'] as Map<String, dynamic>? ?? const {}),
      );
}

class LogDraft {
  const LogDraft({
    required this.date,
    required this.status,
    this.planMealId,
    this.asPlanned = false,
    required this.name,
    this.time,
    this.items = const [],
    this.notes,
    this.choices = const [],
  });
  final String date, name;
  final LogStatus status;
  final String? planMealId, time, notes;
  final bool asPlanned;

  /// What was eaten. For [asPlanned] it is only shown while offline: the server reads the plan itself.
  final List<LogItem> items;
  final List<String> choices;

  Map<String, dynamic> toJson() => {
        'date': date,
        'status': status.name,
        if (planMealId != null) 'planMealId': planMealId,
        if (asPlanned) 'asPlanned': true,
        'name': name,
        if (time != null) 'time': time,
        if (status == LogStatus.eaten && !asPlanned) 'items': [for (final i in items) i.toJson()],
        if (notes != null) 'notes': notes,
        if (asPlanned && choices.isNotEmpty) 'choices': choices,
      };
}

class DayLogs {
  const DayLogs({required this.date, required this.logs, required this.consumed});
  final String date;
  final List<MealLog> logs;
  final Totals consumed;

  MealLog? forPlanMeal(String? id) => id == null ? null : logs.where((l) => l.planMealId == id).firstOrNull;
  List<MealLog> get extra => logs.where((l) => l.planMealId == null).toList();

  factory DayLogs.fromJson(Map<String, dynamic> j) => DayLogs(
        date: j['date'] as String,
        logs: [for (final l in (j['logs'] as List)) MealLog.fromJson(l as Map<String, dynamic>)],
        consumed: Totals.fromJson(j['consumed'] as Map<String, dynamic>),
      );
}

class SavedMeal {
  const SavedMeal({required this.id, required this.name, required this.items});
  final String id, name;
  final List<LogItem> items;

  factory SavedMeal.fromJson(Map<String, dynamic> j) => SavedMeal(
        id: j['id'] as String,
        name: j['name'] as String,
        items: [for (final i in (j['items'] as List)) LogItem.fromJson(i as Map<String, dynamic>)],
      );
}

class WaterEntry {
  const WaterEntry(this.id, this.ml, this.at);
  final String id;
  final int ml;
  final DateTime? at;
}

class WaterDay {
  const WaterDay({required this.date, required this.totalMl, this.goalMl, this.goalIsAuto = false, this.entries = const []});
  final String date;
  final int totalMl;
  final int? goalMl;

  /// The goal is suggested from the profile weight (the user set none).
  final bool goalIsAuto;
  final List<WaterEntry> entries;

  factory WaterDay.fromJson(Map<String, dynamic> j) => WaterDay(
        date: j['date'] as String,
        totalMl: (j['totalMl'] as num).toInt(),
        goalMl: (j['goalMl'] as num?)?.toInt(),
        goalIsAuto: j['goalSource'] == 'auto',
        entries: [
          for (final e in (j['entries'] as List? ?? []))
            WaterEntry(e['id'] as String, (e['ml'] as num).toInt(), DateTime.tryParse(e['at'] as String? ?? '')?.toLocal()),
        ],
      );
}

class WaterHistory {
  const WaterHistory({this.goalMl, required this.days});
  final int? goalMl;
  final List<(String, int)> days;

  factory WaterHistory.fromJson(Map<String, dynamic> j) => WaterHistory(
        goalMl: (j['goalMl'] as num?)?.toInt(),
        days: [for (final d in (j['days'] as List)) (d['date'] as String, (d['totalMl'] as num).toInt())],
      );
}

class Dashboard {
  const Dashboard({
    required this.weightKg,
    required this.weightSource,
    required this.targetWeightKg,
    required this.targets,
    this.targetFromPlan = false,
    this.targetIsEstimate = true,
    required this.planned,
    this.plannedEstimated = false,
    required this.consumed,
    required this.remainingCalories,
    required this.waterMl,
    required this.waterGoalMl,
    required this.plannedMeals,
    required this.eatenPlanned,
    required this.eaten,
    required this.skipped,
    required this.later,
    required this.upcoming,
    required this.latestBody,
  });
  final double? weightKg, targetWeightKg, remainingCalories;
  final String? weightSource;
  final Nutrients? targets;

  /// The daily target comes from the active plan (else from the profile estimate).
  final bool targetFromPlan;

  /// The target is an estimate (profile formula, or AI estimates of plan meals).
  final bool targetIsEstimate;
  final Totals? planned;

  /// The planned total uses AI estimates for meals without written calories.
  final bool plannedEstimated;
  final Totals consumed;
  final int waterMl;
  final int? waterGoalMl;
  final int plannedMeals, eatenPlanned, eaten, skipped, later;
  final ({String id, String name, String time})? upcoming;
  final ({String id, String? visitDate, double? weight, double? bodyFatPercent, double? muscle})? latestBody;

  factory Dashboard.fromJson(Map<String, dynamic> j) {
    final w = j['weight'] as Map<String, dynamic>;
    final m = j['meals'] as Map<String, dynamic>;
    final u = j['upcomingMeal'] as Map<String, dynamic>?;
    final b = j['latestBody'] as Map<String, dynamic>?;
    final water = j['water'] as Map<String, dynamic>;
    return Dashboard(
      weightKg: _d(w['currentKg']),
      weightSource: w['source'] as String?,
      targetWeightKg: _d(w['targetKg']),
      targets: j['targets'] == null ? null : Nutrients.fromJson(j['targets'] as Map<String, dynamic>),
      targetFromPlan: (j['targets'] as Map<String, dynamic>?)?['source'] == 'plan',
      targetIsEstimate: (j['targets'] as Map<String, dynamic>?)?['isEstimate'] != false,
      planned: j['planned'] == null ? null : Totals.fromJson(j['planned'] as Map<String, dynamic>),
      plannedEstimated: (j['planned'] as Map<String, dynamic>?)?['estimated'] == true,
      consumed: Totals.fromJson(j['consumed'] as Map<String, dynamic>),
      remainingCalories: _d(j['remainingCalories']),
      waterMl: (water['totalMl'] as num).toInt(),
      waterGoalMl: (water['goalMl'] as num?)?.toInt(),
      plannedMeals: (m['planned'] as num).toInt(),
      eatenPlanned: (m['eatenPlanned'] as num).toInt(),
      eaten: (m['eaten'] as num).toInt(),
      skipped: (m['skipped'] as num).toInt(),
      later: (m['later'] as num).toInt(),
      upcoming: u == null ? null : (id: u['id'] as String, name: u['name'] as String, time: u['time'] as String),
      latestBody: b == null
          ? null
          : (
              id: b['id'] as String,
              visitDate: b['visitDate'] as String?,
              weight: _d(b['weight']),
              bodyFatPercent: _d(b['bodyFatPercent']),
              muscle: _d(b['skeletalMuscleMass']),
            ),
    );
  }
}

/// Plan adherence for the last 7 days and the current on-plan streak.
class Adherence {
  const Adherence({required this.days, required this.onPlanDays, required this.countedDays, this.percent, required this.streak});
  final List<({String date, int planned, int eaten, double? ratio, bool onPlan})> days;
  final int onPlanDays, countedDays, streak;
  final int? percent;

  factory Adherence.fromJson(Map<String, dynamic> j) => Adherence(
        days: [
          for (final d in (j['days'] as List).cast<Map<String, dynamic>>())
            (
              date: d['date'] as String,
              planned: (d['planned'] as num).toInt(),
              eaten: (d['eaten'] as num).toInt(),
              ratio: (d['ratio'] as num?)?.toDouble(),
              onPlan: d['onPlan'] == true,
            ),
        ],
        onPlanDays: (j['onPlanDays'] as num).toInt(),
        countedDays: (j['countedDays'] as num).toInt(),
        percent: (j['percent'] as num?)?.toInt(),
        streak: (j['streak'] as num).toInt(),
      );
}
