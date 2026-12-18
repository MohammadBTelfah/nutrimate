/// One fasting period; [endedAt] null while still fasting.
class Fast {
  const Fast({required this.id, required this.startedAt, required this.targetHours, this.endedAt});
  final String id;
  final DateTime startedAt;
  final int targetHours;
  final DateTime? endedAt;

  bool get running => endedAt == null;
  DateTime get goalAt => startedAt.add(Duration(hours: targetHours));
  Duration elapsed(DateTime now) => (endedAt ?? now).difference(startedAt);
  double progress(DateTime now) => (elapsed(now).inSeconds / (targetHours * 3600)).clamp(0.0, 1.0);
  bool reached(DateTime now) => !(endedAt ?? now).isBefore(goalAt);

  factory Fast.fromJson(Map<String, dynamic> j) => Fast(
        id: j['id'] as String,
        startedAt: DateTime.parse(j['startedAt'] as String).toLocal(),
        targetHours: j['targetHours'] as int,
        endedAt: j['endedAt'] == null ? null : DateTime.parse(j['endedAt'] as String).toLocal(),
      );
}

class FastingState {
  const FastingState({this.current, this.history = const []});
  final Fast? current;
  final List<Fast> history;

  factory FastingState.fromJson(Map<String, dynamic> j) => FastingState(
        current: j['current'] == null ? null : Fast.fromJson(j['current'] as Map<String, dynamic>),
        history: [for (final f in (j['history'] as List? ?? const [])) Fast.fromJson(f as Map<String, dynamic>)],
      );
}

/// Common fasting:eating splits, by fasting hours.
const fastingProtocols = [12, 14, 16, 18, 20, 23];

/// Notification id for "fast goal reached" (outside the meal/water reminder ranges).
const fastNotificationId = 20000;

/// Home status: fasting until the goal, or the eating window left after the last fast
/// (24 h minus its fasting hours, e.g. 8 h after a 16:8 fast). Null when neither applies.
({bool fasting, DateTime until})? fastingStatus(FastingState s, DateTime now) {
  final c = s.current;
  if (c != null) return (fasting: true, until: c.goalAt);
  final last = s.history.isEmpty ? null : s.history.first;
  final ended = last?.endedAt;
  if (last == null || ended == null || last.targetHours >= 24) return null;
  final close = ended.add(Duration(hours: 24 - last.targetHours));
  return now.isBefore(close) ? (fasting: false, until: close) : null;
}
