/// Nutrition plan models. Values are the dietitian's, as confirmed by the user;
/// the app never recalculates or "fixes" them.
library;

enum PlanStatus {
  extracting,
  review,
  confirmed,
  failed;

  static PlanStatus parse(String v) =>
      PlanStatus.values.firstWhere((s) => s.name == v, orElse: () => PlanStatus.failed);
}

double? _d(Object? v) => v is num ? v.toDouble() : null;
String? _s(Object? v) => v is String && v.isNotEmpty ? v : null;

class PlanItem {
  const PlanItem({required this.name, this.quantity, this.unit, this.notes});
  final String name;
  final double? quantity;
  final String? unit;
  final String? notes;

  /// Options of an item written as alternatives ("شاي أو قهوة", "tea or coffee", "rice / bulgur"); null if it has none.
  List<String>? get alternatives {
    final parts = name.split(RegExp(r'\s+(?:أو|او|or)\s+|\s+/\s+', caseSensitive: false)).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    return parts.length >= 2 && parts.length <= 6 ? parts : null;
  }

  factory PlanItem.fromJson(Map<String, dynamic> j) =>
      PlanItem(name: j['name'] as String, quantity: _d(j['quantity']), unit: _s(j['unit']), notes: _s(j['notes']));

  Map<String, dynamic> toJson() => {
        'name': name,
        if (quantity != null) 'quantity': quantity,
        if (unit != null) 'unit': unit,
        if (notes != null) 'notes': notes,
      };
}

class PlanMeal {
  const PlanMeal({
    this.id,
    required this.name,
    this.day,
    this.time,
    this.scheduledTime,
    this.items = const [],
    this.instructions,
    this.calories,
    this.proteinG,
    this.carbsG,
    this.fatG,
    this.estimate,
  });
  final String? id;
  final String name;

  /// AI estimate from the listed foods, used only where no calories are written.
  final MacroTotals? estimate;

  /// Calories shown for the meal: written, else the estimate.
  bool get usesEstimate => calories == null && estimate?.calories != null;
  MacroTotals get shown => usesEstimate ? estimate! : MacroTotals(calories: calories, proteinG: proteinG, carbsG: carbsG, fatG: fatG);

  /// Day of a multi-day plan (1–7); null = the same every day.
  final int? day;

  /// "HH:mm" as written in the plan.
  final String? time;

  /// User's own reminder time; overrides [time] in the daily schedule.
  final String? scheduledTime;
  final List<PlanItem> items;
  final String? instructions;
  final double? calories;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;

  String? get effectiveTime => scheduledTime ?? time;

  factory PlanMeal.fromJson(Map<String, dynamic> j) => PlanMeal(
        id: _s(j['id']),
        name: j['name'] as String,
        day: j['day'] as int?,
        time: _s(j['time']),
        scheduledTime: _s(j['scheduledTime']),
        items: [for (final i in (j['items'] as List? ?? const [])) PlanItem.fromJson(i as Map<String, dynamic>)],
        instructions: _s(j['instructions']),
        calories: _d(j['calories']),
        proteinG: _d(j['proteinG']),
        carbsG: _d(j['carbsG']),
        fatG: _d(j['fatG']),
        estimate: MacroTotals.fromJson(j['estimate']),
      );

  /// Body for the confirm endpoint (no ids or schedule overrides).
  Map<String, dynamic> toJson() => {
        'name': name,
        if (day != null) 'day': day,
        if (time != null) 'time': time,
        'items': [for (final i in items) i.toJson()],
        if (instructions != null) 'instructions': instructions,
        if (calories != null) 'calories': calories,
        if (proteinG != null) 'proteinG': proteinG,
        if (carbsG != null) 'carbsG': carbsG,
        if (fatG != null) 'fatG': fatG,
      };
}

class MacroTotals {
  const MacroTotals({this.calories, this.proteinG, this.carbsG, this.fatG});
  final double? calories;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;

  bool get isEmpty => calories == null && proteinG == null && carbsG == null && fatG == null;

  static MacroTotals? fromJson(Object? j) => j is Map<String, dynamic>
      ? MacroTotals(calories: _d(j['calories']), proteinG: _d(j['proteinG']), carbsG: _d(j['carbsG']), fatG: _d(j['fatG']))
      : null;

  /// Sum of per-meal values; null for a nutrient when any meal lacks it.
  static MacroTotals sumOf(List<PlanMeal> meals) {
    double? sum(double? Function(PlanMeal) f) {
      if (meals.isEmpty || meals.any((m) => f(m) == null)) return null;
      return meals.fold<double>(0, (s, m) => s + f(m)!);
    }

    return MacroTotals(
      calories: sum((m) => m.calories),
      proteinG: sum((m) => m.proteinG),
      carbsG: sum((m) => m.carbsG),
      fatG: sum((m) => m.fatG),
    );
  }

  /// Sum of what each meal shows (written values, else the AI estimate).
  static MacroTotals shownSumOf(List<PlanMeal> meals) => sumOf([
        for (final m in meals)
          PlanMeal(name: m.name, calories: m.shown.calories, proteinG: m.shown.proteinG, carbsG: m.shown.carbsG, fatG: m.shown.fatG),
      ]);

  Map<String, dynamic> toJson() => {
        if (calories != null) 'calories': calories,
        if (proteinG != null) 'proteinG': proteinG,
        if (carbsG != null) 'carbsG': carbsG,
        if (fatG != null) 'fatG': fatG,
      };
}

class PlanIssue {
  const PlanIssue({required this.code, this.mealIndex, this.itemIndex, this.detail});
  final String code;
  final int? mealIndex;
  final int? itemIndex;
  final String? detail;

  factory PlanIssue.fromJson(Map<String, dynamic> j) => PlanIssue(
        code: j['code'] as String,
        mealIndex: j['mealIndex'] as int?,
        itemIndex: j['itemIndex'] as int?,
        detail: _s(j['detail']),
      );
}

class NutritionPlan {
  const NutritionPlan({
    required this.id,
    this.title,
    required this.status,
    this.isActive = false,
    this.meals = const [],
    this.dailyTotals,
    this.notes,
    this.aiWarnings = const [],
    this.issues = const [],
    this.failureCode,
    this.canRetry = false,
    required this.createdAt,
    this.cycleStart,
    this.estimatedAt,
    this.generated = false,
  });
  final String id;

  /// When the AI meal estimates were made (null = never asked).
  final DateTime? estimatedAt;

  /// Made by the AI for a week without the dietitian: every value is an estimate.
  final bool generated;

  /// A confirmed plan with meals that list foods but no calories, not yet estimated.
  bool get needsEstimate =>
      status == PlanStatus.confirmed &&
      estimatedAt == null &&
      meals.any((m) => m.calories == null && m.estimate == null && m.items.isNotEmpty);
  final String? title;
  final PlanStatus status;
  final bool isActive;
  final List<PlanMeal> meals;

  /// Local date counted as day 1 ("YYYY-MM-DD"); null for plans not yet confirmed.
  final String? cycleStart;

  /// Days the plan repeats over (1 for a single-day plan).
  int get cycleDays => meals.fold(1, (m, e) => e.day != null && e.day! > m ? e.day! : m);

  /// The plan's day on [date] ("YYYY-MM-DD"), repeating every [cycleDays].
  int dayOn(String date) {
    final start = cycleStart;
    if (cycleDays <= 1 || start == null) return 1;
    final diff = DateTime.parse('${date}T00:00:00Z').difference(DateTime.parse('${start}T00:00:00Z')).inDays;
    return diff % cycleDays + 1;
  }

  /// That day's meals plus the ones without a day, in plan order.
  List<PlanMeal> mealsForDay(int day) => [for (final m in meals) if (m.day == null || m.day == day) m];

  /// [cycleStart] for which [date] is day [day].
  static String startFor(String date, int day) {
    final d = DateTime.parse('${date}T00:00:00Z').subtract(Duration(days: day - 1));
    return d.toIso8601String().substring(0, 10);
  }

  /// Daily totals as stated in the document (may be null).
  final MacroTotals? dailyTotals;
  final String? notes;
  final List<String> aiWarnings;
  final List<PlanIssue> issues;
  final String? failureCode;
  final bool canRetry;
  final DateTime createdAt;

  /// One day's meals ordered by their effective time; meals without a time keep plan order at the end.
  List<PlanMeal> scheduleFor(int day) {
    final indexed = mealsForDay(day).indexed.toList();
    indexed.sort((a, b) {
      final ta = a.$2.effectiveTime, tb = b.$2.effectiveTime;
      if (ta == null && tb == null) return a.$1.compareTo(b.$1);
      if (ta == null) return 1;
      if (tb == null) return -1;
      final c = ta.compareTo(tb);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  factory NutritionPlan.fromJson(Map<String, dynamic> j) => NutritionPlan(
        id: j['id'] as String,
        title: _s(j['title']),
        status: PlanStatus.parse(j['status'] as String),
        isActive: j['isActive'] == true,
        meals: [for (final m in (j['meals'] as List? ?? const [])) PlanMeal.fromJson(m as Map<String, dynamic>)],
        dailyTotals: MacroTotals.fromJson(j['dailyTotals']),
        notes: _s(j['notes']),
        aiWarnings: [for (final w in (j['aiWarnings'] as List? ?? const [])) w as String],
        issues: [for (final i in (j['issues'] as List? ?? const [])) PlanIssue.fromJson(i as Map<String, dynamic>)],
        failureCode: _s(j['failureCode']),
        canRetry: j['canRetry'] == true,
        createdAt: DateTime.parse(j['createdAt'] as String),
        cycleStart: _s(j['cycleStart']),
        estimatedAt: j['estimatedAt'] == null ? null : DateTime.parse(j['estimatedAt'] as String),
        generated: j['generated'] == true,
      );
}

class PlanSummary {
  const PlanSummary({
    required this.id,
    this.title,
    required this.status,
    required this.isActive,
    required this.mealCount,
    this.cycleDays = 1,
    this.dailyTotals,
    this.failureCode,
    required this.createdAt,
    this.endedAt,
  });
  final String id;
  final String? title;
  final PlanStatus status;
  final bool isActive;

  /// When a newer plan replaced this one.
  final DateTime? endedAt;
  final int mealCount;
  final int cycleDays;
  final MacroTotals? dailyTotals;
  final String? failureCode;
  final DateTime createdAt;

  factory PlanSummary.fromJson(Map<String, dynamic> j) => PlanSummary(
        id: j['id'] as String,
        title: _s(j['title']),
        status: PlanStatus.parse(j['status'] as String),
        isActive: j['isActive'] == true,
        mealCount: j['mealCount'] as int? ?? 0,
        cycleDays: j['cycleDays'] as int? ?? 1,
        dailyTotals: MacroTotals.fromJson(j['dailyTotals']),
        failureCode: _s(j['failureCode']),
        createdAt: DateTime.parse(j['createdAt'] as String),
        endedAt: j['endedAt'] == null ? null : DateTime.parse(j['endedAt'] as String),
      );
}

/// The user's reviewed version sent to POST /plans/:id/confirm.
class PlanDraft {
  const PlanDraft({required this.title, required this.meals, this.dailyTotals, this.notes, this.startDay});
  final String title;
  final List<PlanMeal> meals;
  final MacroTotals? dailyTotals;
  final String? notes;

  /// Local date (YYYY-MM-DD) the plan starts on as day 1 when it is activated.
  final String? startDay;

  Map<String, dynamic> toJson({required bool activate}) => {
        'title': title,
        'meals': [for (final m in meals) m.toJson()],
        if (dailyTotals != null && !dailyTotals!.isEmpty) 'dailyTotals': dailyTotals!.toJson(),
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
        'activate': activate,
        if (activate && startDay != null) 'cycleStart': startDay,
      };
}
