import 'dart:convert';

/// User's reminder choices, stored on this device only.
class ReminderSettings {
  const ReminderSettings({
    this.mealsEnabled = false,
    this.mealLeadMinutes = 0,
    this.waterEnabled = false,
    this.waterStart = '09:00',
    this.waterEnd = '21:00',
    this.waterEveryMinutes = 120,
    this.quietEnabled = false,
    this.quietStart = '22:00',
    this.quietEnd = '07:00',
    this.weeklyEnabled = false,
    this.weeklyDay = DateTime.saturday,
    this.weeklyTime = '10:00',
  });

  /// Weekly check-in: InBody visit reminder, then "upload next week's plan" 3 hours later.
  final bool weeklyEnabled;

  /// DateTime.monday (1) … DateTime.sunday (7).
  final int weeklyDay;
  final String weeklyTime;

  final bool mealsEnabled;

  /// Minutes before the meal time (0 = at the meal time).
  final int mealLeadMinutes;
  final bool waterEnabled;
  final String waterStart, waterEnd;
  final int waterEveryMinutes;
  final bool quietEnabled;
  final String quietStart, quietEnd;

  static const leadOptions = [0, 5, 10, 15, 30];
  static const everyOptions = [60, 90, 120, 180];

  ReminderSettings copyWith({
    bool? mealsEnabled,
    int? mealLeadMinutes,
    bool? waterEnabled,
    String? waterStart,
    String? waterEnd,
    int? waterEveryMinutes,
    bool? quietEnabled,
    String? quietStart,
    String? quietEnd,
    bool? weeklyEnabled,
    int? weeklyDay,
    String? weeklyTime,
  }) =>
      ReminderSettings(
        mealsEnabled: mealsEnabled ?? this.mealsEnabled,
        mealLeadMinutes: mealLeadMinutes ?? this.mealLeadMinutes,
        waterEnabled: waterEnabled ?? this.waterEnabled,
        waterStart: waterStart ?? this.waterStart,
        waterEnd: waterEnd ?? this.waterEnd,
        waterEveryMinutes: waterEveryMinutes ?? this.waterEveryMinutes,
        quietEnabled: quietEnabled ?? this.quietEnabled,
        quietStart: quietStart ?? this.quietStart,
        quietEnd: quietEnd ?? this.quietEnd,
        weeklyEnabled: weeklyEnabled ?? this.weeklyEnabled,
        weeklyDay: weeklyDay ?? this.weeklyDay,
        weeklyTime: weeklyTime ?? this.weeklyTime,
      );

  Map<String, Object> toJson() => {
        'mealsEnabled': mealsEnabled,
        'mealLeadMinutes': mealLeadMinutes,
        'waterEnabled': waterEnabled,
        'waterStart': waterStart,
        'waterEnd': waterEnd,
        'waterEveryMinutes': waterEveryMinutes,
        'quietEnabled': quietEnabled,
        'quietStart': quietStart,
        'quietEnd': quietEnd,
        'weeklyEnabled': weeklyEnabled,
        'weeklyDay': weeklyDay,
        'weeklyTime': weeklyTime,
      };

  String encode() => jsonEncode(toJson());

  /// Unknown or invalid stored values fall back to the defaults.
  factory ReminderSettings.decode(String? raw) {
    const d = ReminderSettings();
    if (raw == null) return d;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      bool b(String k, bool def) => j[k] is bool ? j[k] as bool : def;
      String time(String k, String def) => j[k] is String && minutesOf(j[k] as String) != null ? j[k] as String : def;
      int opt(String k, List<int> allowed, int def) => allowed.contains(j[k]) ? j[k] as int : def;
      return ReminderSettings(
        mealsEnabled: b('mealsEnabled', d.mealsEnabled),
        mealLeadMinutes: opt('mealLeadMinutes', leadOptions, d.mealLeadMinutes),
        waterEnabled: b('waterEnabled', d.waterEnabled),
        waterStart: time('waterStart', d.waterStart),
        waterEnd: time('waterEnd', d.waterEnd),
        waterEveryMinutes: opt('waterEveryMinutes', everyOptions, d.waterEveryMinutes),
        quietEnabled: b('quietEnabled', d.quietEnabled),
        quietStart: time('quietStart', d.quietStart),
        quietEnd: time('quietEnd', d.quietEnd),
        weeklyEnabled: b('weeklyEnabled', d.weeklyEnabled),
        weeklyDay: opt('weeklyDay', const [1, 2, 3, 4, 5, 6, 7], d.weeklyDay),
        weeklyTime: time('weeklyTime', d.weeklyTime),
      );
    } catch (_) {
      return d;
    }
  }
}

/// "HH:mm" → minutes after midnight, or null.
int? minutesOf(String hhmm) {
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(hhmm);
  return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

/// Whether [minute] (after midnight) falls in the quiet window; the window may cross midnight.
bool inQuietHours(ReminderSettings s, int minute) {
  if (!s.quietEnabled) return false;
  final a = minutesOf(s.quietStart)!, b = minutesOf(s.quietEnd)!;
  if (a == b) return false;
  return a < b ? minute >= a && minute < b : minute >= a || minute < b;
}

enum ReminderKind { meal, water, checkIn, newPlan }

class PlannedReminder {
  const PlannedReminder({required this.id, required this.at, required this.kind, this.mealName, this.mealTime});
  final int id;
  final DateTime at;
  final ReminderKind kind;
  final String? mealName, mealTime;

  @override
  String toString() => '$kind@$at#$id';
}

/// A meal the reminders are built from.
typedef ReminderMeal = ({String id, String name, String time});

/// How many days ahead reminders are scheduled; refreshed whenever the app runs.
const reminderDays = 7;

/// ID ranges: meals 1000–4999, water 5000–8899, weekly 8900–8999 (all rebuilt on every sync), "remind me later" 9000+.
const mealIdBase = 1000, waterIdBase = 5000, weeklyIdBase = 8900, laterIdBase = 9000;

/// Reminders for the next [reminderDays] days. Pure: no clock, no I/O.
///
/// Today's reminder for a meal already recorded is skipped, and so are today's
/// water reminders once the user's own goal is reached. Nothing is scheduled
/// in the past or inside quiet hours.
List<PlannedReminder> planReminders({
  required ReminderSettings settings,
  /// Meals of the plan on a given calendar day (weekly plans differ by day).
  required List<ReminderMeal> Function(DateTime day) mealsOn,
  required Set<String> recordedToday,
  required bool waterGoalReachedToday,
  required DateTime now,
}) {
  final out = <PlannedReminder>[];
  final today = DateTime(now.year, now.month, now.day);
  for (var d = 0; d < reminderDays; d++) {
    final day = DateTime(today.year, today.month, today.day + d);
    if (settings.mealsEnabled) {
      for (final (i, m) in mealsOn(day).take(40).indexed) {
        final t = minutesOf(m.time);
        if (t == null || (d == 0 && recordedToday.contains(m.id))) continue;
        final at = DateTime(day.year, day.month, day.day, 0, t - settings.mealLeadMinutes);
        final minute = at.hour * 60 + at.minute;
        if (!at.isAfter(now) || inQuietHours(settings, minute)) continue;
        out.add(PlannedReminder(id: mealIdBase + d * 50 + i, at: at, kind: ReminderKind.meal, mealName: m.name, mealTime: m.time));
      }
    }
    if (settings.waterEnabled && !(d == 0 && waterGoalReachedToday)) {
      final start = minutesOf(settings.waterStart)!, end = minutesOf(settings.waterEnd)!;
      var k = 0;
      for (var t = start; t <= end && k < 50; t += settings.waterEveryMinutes, k++) {
        final at = DateTime(day.year, day.month, day.day, 0, t);
        if (!at.isAfter(now) || inQuietHours(settings, t)) continue;
        out.add(PlannedReminder(id: waterIdBase + d * 100 + k, at: at, kind: ReminderKind.water));
      }
    }
    if (settings.weeklyEnabled && day.weekday == settings.weeklyDay) {
      final t = minutesOf(settings.weeklyTime)!;
      final checkIn = DateTime(day.year, day.month, day.day, 0, t);
      // The plan reminder comes 3 hours later, but not after 23:00 (or with the check-in, when that is later).
      final plan = DateTime(day.year, day.month, day.day, 0, t >= 23 * 60 ? t : (t + 180).clamp(t, 23 * 60));
      if (checkIn.isAfter(now)) out.add(PlannedReminder(id: weeklyIdBase, at: checkIn, kind: ReminderKind.checkIn));
      if (plan.isAfter(now)) out.add(PlannedReminder(id: weeklyIdBase + 1, at: plan, kind: ReminderKind.newPlan));
    }
  }
  return out;
}

/// Stable id for a "remind me later" reminder of one planned meal.
int laterIdFor(String planMealId) => laterIdBase + (planMealId.hashCode & 0x3FF);

/// While fasting, meal reminders before the fast's goal are left out (water reminders stay).
List<PlannedReminder> skipDuringFast(List<PlannedReminder> list, DateTime? fastUntil) => fastUntil == null
    ? list
    : [for (final r in list) if (r.kind != ReminderKind.meal || !r.at.isBefore(fastUntil)) r];
