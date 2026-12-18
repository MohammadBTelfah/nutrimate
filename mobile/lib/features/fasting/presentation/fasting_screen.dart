import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../reminders/data/notifier.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/fasting_repository.dart';
import '../domain/fast.dart';

final fastingProvider = FutureProvider.autoDispose<FastingState>((ref) => ref.watch(fastingRepositoryProvider).state());

String fmtDuration(Duration d) {
  final s = d.isNegative ? Duration.zero : d;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(s.inHours)}:${two(s.inMinutes % 60)}:${two(s.inSeconds % 60)}';
}

/// Intermittent fasting timer: start with a goal, watch it count, end it.
class FastingScreen extends ConsumerStatefulWidget {
  const FastingScreen({super.key});

  @override
  ConsumerState<FastingScreen> createState() => _FastingScreenState();
}

class _FastingScreenState extends ConsumerState<FastingScreen> {
  Timer? _tick;
  int _target = 16;
  DateTime? _startedEarlier;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(fastingProvider).value?.current != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  DateTime get _now => ref.read(clockProvider)();

  Future<void> _run(Future<void> Function() action) async {
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      ref.invalidate(fastingProvider);
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() => _run(() async {
        final t = AppLocalizations.of(context);
        final fast = await ref.read(fastingRepositoryProvider).start(_target, startedAt: _startedEarlier);
        _startedEarlier = null;
        final n = ref.read(notifierProvider);
        if (fast.goalAt.isAfter(_now) && await n.ensurePermission()) {
          await n.schedule(
            id: fastNotificationId,
            at: fast.goalAt,
            channel: 'fasting',
            channelName: t.fastingTitle,
            title: t.fastDoneTitle,
            body: t.fastDoneBody(fast.targetHours),
            route: '/fasting',
          );
        }
      });

  Future<void> _end(Fast f) async {
    final t = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.endFastQ),
        content: Text(t.endFastBody(fmtDuration(f.elapsed(_now)))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          FilledButton(key: const Key('endFastConfirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.endFast)),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await ref.read(fastingRepositoryProvider).end(f.id);
      await ref.read(notifierProvider).cancel(fastNotificationId);
    });
  }

  Future<void> _pickEarlierStart() async {
    final now = _now;
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now.subtract(const Duration(hours: 1))));
    if (picked == null) return;
    var at = DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
    // A time later than now means last night.
    if (at.isAfter(now)) at = at.subtract(const Duration(days: 1));
    setState(() => _startedEarlier = at);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final state = ref.watch(fastingProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.fastingTitle), actions: const [LanguageToggle()]),
      body: SafeArea(
        child: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(failureMessage(t, e)),
              TextButton(onPressed: () => ref.invalidate(fastingProvider), child: Text(t.retry)),
            ]),
          ),
          data: (s) => RefreshIndicator(
            onRefresh: () => ref.refresh(fastingProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (s.current != null) _running(context, s.current!) else _idle(context),
                FormError(_error),
                if (s.history.isNotEmpty) ...[
                  SectionTitle(t.fastHistory),
                  for (final f in s.history) _HistoryTile(fast: f),
                ],
                const SizedBox(height: 8),
                Text(t.fastingNote, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _idle(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final time = TimeOfDay.fromDateTime(_startedEarlier ?? _now).format(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.chooseFast, style: text.titleMedium),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in fastingProtocols)
                ChoiceChip(
                  key: Key('protocol_$h'),
                  label: Text(t.fastSplit(h, 24 - h)),
                  selected: _target == h,
                  onSelected: (_) => setState(() => _target = h),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ListTile(
            key: const Key('fastStartTime'),
            contentPadding: EdgeInsets.zero,
            leading: const IconBadge(Icons.schedule_rounded),
            title: Text(_startedEarlier == null ? t.fastStartsNow : t.fastStartedAt(time)),
            subtitle: Text(t.fastStartedEarlierHint),
            onTap: _pickEarlierStart,
          ),
          const SizedBox(height: 8),
          SubmitButton(key: const Key('startFast'), label: t.startFast, busy: _busy, onPressed: _start),
        ],
      ),
    );
  }

  Widget _running(BuildContext context, Fast f) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final now = _now;
    final reached = f.reached(now);
    final goal = DateFormat.E(Localizations.localeOf(context).toString()).add_jm().format(f.goalAt);
    return AppCard(
      key: const Key('fastRunning'),
      child: Column(
        children: [
          Text(t.fastSplit(f.targetHours, 24 - f.targetHours), style: text.titleMedium),
          const SizedBox(height: 16),
          SizedBox.square(
            dimension: 220,
            child: CustomPaint(
              painter: _Ring(f.progress(now), reached ? context.muted : AppColors.accent),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(t.fastElapsed, style: text.bodySmall),
                  Text(fmtDuration(f.elapsed(now)), key: const Key('fastElapsed'), style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                  Text(
                    reached ? t.fastGoalReached : t.fastRemaining(fmtDuration(f.goalAt.difference(now))),
                    key: const Key('fastRemaining'),
                    style: text.bodySmall?.copyWith(color: reached ? context.muted : null, fontWeight: reached ? FontWeight.w700 : null),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(t.fastEndsAt(goal), style: text.bodyMedium),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('endFast'),
              onPressed: _busy ? null : () => _end(f),
              icon: const Icon(Icons.restaurant_rounded),
              label: Text(t.endFast),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(10);
    final base = Paint()
      ..color = AppColors.cream200
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base);
    if (value > 0) canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * value, false, arc);
  }

  @override
  bool shouldRepaint(_Ring old) => old.value != value || old.color != color;
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.fast});
  final Fast fast;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final reached = fast.reached(fast.endedAt!);
    final day = DateFormat.MMMEd(Localizations.localeOf(context).toString()).format(fast.startedAt);
    final d = fast.elapsed(fast.endedAt!);
    return ListTile(
      key: Key('fast_${fast.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(reached ? Icons.check_circle_rounded : Icons.timelapse_rounded, color: reached ? context.muted : AppColors.accent),
      title: Text(t.fastHistoryLine(d.inHours, d.inMinutes % 60, fast.targetHours)),
      subtitle: Text(day),
    );
  }
}
