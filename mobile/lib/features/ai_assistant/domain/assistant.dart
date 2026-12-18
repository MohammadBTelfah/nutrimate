import '../../tracking/domain/tracking.dart';

double? _d(Object? v) => (v as num?)?.toDouble();

/// One food the AI thinks it sees in a meal photo. Always an estimate.
class PhotoItem {
  const PhotoItem({required this.name, this.grams, this.nutrients = const Nutrients(), this.confidence = 'low'});
  final String name;
  final double? grams;
  final Nutrients nutrients;
  final String confidence;

  factory PhotoItem.fromJson(Map<String, dynamic> j) => PhotoItem(
        name: j['name'] as String,
        grams: _d(j['estimatedGrams']),
        nutrients: Nutrients.fromJson(j),
        confidence: j['confidence'] as String? ?? 'low',
      );

  LogItem toLogItem() => LogItem(name: name, amount: grams, unit: grams == null ? null : 'g', nutrients: nutrients, basis: 'estimate');
}

class PhotoEstimate {
  const PhotoEstimate({required this.isFood, required this.items, this.warnings = const []});
  final bool isFood;
  final List<PhotoItem> items;
  final List<String> warnings;

  factory PhotoEstimate.fromJson(Map<String, dynamic> j) => PhotoEstimate(
        isFood: j['isFood'] as bool? ?? false,
        items: [for (final i in (j['items'] as List? ?? const [])) PhotoItem.fromJson(i as Map<String, dynamic>)],
        warnings: [for (final w in (j['warnings'] as List? ?? const [])) w as String],
      );
}

class ChatMessage {
  const ChatMessage(this.fromUser, this.text);
  final bool fromUser;
  final String text;
  Map<String, dynamic> toJson() => {'role': fromUser ? 'user' : 'assistant', 'content': text};
}

/// Numbers computed by the server from the user's own records.
class WeeklyStats {
  const WeeklyStats({
    required this.from,
    required this.to,
    this.daysWithRecords = 0,
    this.plannedMeals = 0,
    this.eatenPlanned = 0,
    this.skippedPlanned = 0,
    this.extraMeals = 0,
    this.avgCaloriesRecorded,
    this.itemsWithoutCalories = 0,
    this.calorieTarget,
    this.waterGoalMl,
    this.waterGoalDays = 0,
    this.weightStart,
    this.weightEnd,
  });
  final String from, to;
  final int daysWithRecords, plannedMeals, eatenPlanned, skippedPlanned, extraMeals, itemsWithoutCalories, waterGoalDays;
  final double? avgCaloriesRecorded, calorieTarget, waterGoalMl, weightStart, weightEnd;

  factory WeeklyStats.fromJson(Map<String, dynamic> j) => WeeklyStats(
        from: j['from'] as String,
        to: j['to'] as String,
        daysWithRecords: j['daysWithRecords'] as int? ?? 0,
        plannedMeals: j['plannedMeals'] as int? ?? 0,
        eatenPlanned: j['eatenPlanned'] as int? ?? 0,
        skippedPlanned: j['skippedPlanned'] as int? ?? 0,
        extraMeals: j['extraMeals'] as int? ?? 0,
        avgCaloriesRecorded: _d(j['avgCaloriesRecorded']),
        itemsWithoutCalories: j['itemsWithoutCalories'] as int? ?? 0,
        calorieTarget: _d(j['calorieTarget']),
        waterGoalMl: _d(j['waterGoalMl']),
        waterGoalDays: j['waterGoalDays'] as int? ?? 0,
        weightStart: _d(j['weightStart']),
        weightEnd: _d(j['weightEnd']),
      );
}

class WeeklySummary {
  const WeeklySummary({required this.headline, this.wins = const [], this.focus = const [], this.tip});
  final String headline;
  final List<String> wins, focus;
  final String? tip;

  factory WeeklySummary.fromJson(Map<String, dynamic> j) => WeeklySummary(
        headline: j['headline'] as String? ?? '',
        wins: [for (final s in (j['wins'] as List? ?? const [])) s as String],
        focus: [for (final s in (j['focus'] as List? ?? const [])) s as String],
        tip: j['tip'] as String?,
      );
}

class WeeklyInsight {
  const WeeklyInsight({required this.stats, this.summary});
  final WeeklyStats stats;

  /// Null when there were no records this week (nothing to summarize, no AI call).
  final WeeklySummary? summary;

  factory WeeklyInsight.fromJson(Map<String, dynamic> j) => WeeklyInsight(
        stats: WeeklyStats.fromJson(j['stats'] as Map<String, dynamic>),
        summary: j['summary'] == null ? null : WeeklySummary.fromJson(j['summary'] as Map<String, dynamic>),
      );
}

/// One AI-suggested swap (values are AI estimates).
class SwapOption {
  const SwapOption({required this.name, this.amount, this.unit, required this.nutrients, this.note});
  final String name;
  final double? amount;
  final String? unit;
  final Nutrients nutrients;
  final String? note;

  factory SwapOption.fromJson(Map<String, dynamic> j) => SwapOption(
        name: j['name'] as String,
        amount: (j['amount'] as num?)?.toDouble(),
        unit: j['unit'] as String?,
        nutrients: Nutrients.fromJson(j),
        note: j['note'] as String?,
      );
}

class FoodSwapResult {
  const FoodSwapResult({required this.food, this.originalCalories, this.originalProteinG, required this.options});
  final String food;
  final double? originalCalories, originalProteinG;
  final List<SwapOption> options;

  factory FoodSwapResult.fromJson(Map<String, dynamic> j) {
    final o = j['original'] as Map<String, dynamic>?;
    return FoodSwapResult(
      food: j['food'] as String,
      originalCalories: (o?['calories'] as num?)?.toDouble(),
      originalProteinG: (o?['proteinG'] as num?)?.toDouble(),
      options: [for (final x in (j['options'] as List? ?? [])) SwapOption.fromJson(x as Map<String, dynamic>)],
    );
  }
}
