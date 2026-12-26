import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../reminders/data/notifier.dart';
import '../../reminders/domain/reminders.dart';
import '../../tracking/data/tracking_repository.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../../tracking/presentation/tracking_widgets.dart';
import '../data/plans_repository.dart';
import '../domain/nutrition_plan.dart';
import 'plan_widgets.dart';
import 'swap_sheet.dart';
import '../../../app/app_shell.dart';
import 'plans_providers.dart';

/// Today: the active plan's meals by time, with what the user actually did for
/// each, plus extra meals. Planned meals count as eaten only when recorded.
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  String? _busyMeal;

  Future<void> _guard(String id, Future<void> Function() f) async {
    final t = AppLocalizations.of(context);
    setState(() => _busyMeal = id);
    try {
      await f();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _busyMeal = null);
    }
  }

  /// On a multi-day plan the time is set once for the meal on every day (matched by name).
  Future<void> _setTime(NutritionPlan plan, PlanMeal meal, String? time) => _guard(meal.id!, () async {
        final t = AppLocalizations.of(context);
        final messenger = ScaffoldMessenger.of(context);
        final key = meal.name.trim();
        final ids = plan.cycleDays > 1
            ? [for (final m in plan.meals) if (m.id != null && m.name.trim() == key) m.id!]
            : [meal.id!];
        await ref.read(plansRepositoryProvider).updateSchedule(plan.id, {for (final id in ids) id: time});
        invalidatePlans(ref, plan.id);
        if (ids.length > 1) messenger.showSnackBar(SnackBar(content: Text(t.timeAllDays(meal.name))));
      });

  Future<void> _pickDay(NutritionPlan plan, String date, int current) async {
    final t = AppLocalizations.of(context);
    final day = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(t.whichDayToday, style: Theme.of(ctx).textTheme.titleMedium),
              ),
              for (var n = 1; n <= plan.cycleDays; n++)
                ListTile(
                  key: Key('pickDay_$n'),
                  leading: Icon(n == current ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
                  title: Text(t.dayN(n)),
                  onTap: () => Navigator.pop(ctx, n),
                ),
            ],
          ),
        ),
      ),
    );
    if (day == null || day == current) return;
    await _guard('cycle', () async {
      await ref.read(plansRepositoryProvider).updateCycle(plan.id, NutritionPlan.startFor(date, day));
      invalidatePlans(ref, plan.id);
    });
  }

  Future<void> _edit(NutritionPlan plan, PlanMeal meal) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: parseHhmm(meal.effectiveTime) ?? TimeOfDay.now(),
      helpText: meal.name,
    );
    if (picked == null) return;
    final value = toHhmm(picked);
    // Picking the plan's own time clears the override.
    await _setTime(plan, meal, value == meal.time ? null : value);
  }

  Future<void> _remindLater(PlanMeal meal) async {
    final t = AppLocalizations.of(context);
    final minutes = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(t.remindIn, style: Theme.of(ctx).textTheme.titleMedium),
            ),
            for (final n in const [15, 30, 60, 120])
              ListTile(
                key: Key('laterIn_$n'),
                leading: const Icon(Icons.alarm_rounded),
                title: Text(t.minutesShort(n)),
                onTap: () => Navigator.pop(ctx, n),
              ),
          ],
        ),
      ),
    );
    if (minutes == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final localizations = MaterialLocalizations.of(context);
    final notifier = ref.read(notifierProvider);
    try {
      if (!await notifier.ensurePermission()) {
        messenger.showSnackBar(SnackBar(content: Text(t.notifDenied)));
        return;
      }
      final at = ref.read(clockProvider)().add(Duration(minutes: minutes));
      await notifier.schedule(
        id: laterIdFor(meal.id!),
        at: at,
        channel: 'meals',
        channelName: t.channelMeals,
        title: t.reminderLaterTitle(meal.name),
        body: t.reminderLaterBody,
        route: '/schedule',
      );
      messenger.showSnackBar(SnackBar(content: Text(t.remindSet(localizations.formatTimeOfDay(TimeOfDay.fromDateTime(at))))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    }
  }

  /// "Ate as planned": first asks which option was eaten for items written as alternatives.
  Future<void> _ateAsPlanned(PlanMeal meal) async {
    final options = [for (final i in meal.items) ?i.alternatives];
    if (options.isEmpty) return _record(meal, LogStatus.eaten, asPlanned: true);
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ChoicesSheet(meal: meal.name, options: options),
    );
    if (picked != null) await _record(meal, LogStatus.eaten, asPlanned: true, choices: picked);
  }

  Future<void> _record(PlanMeal meal, LogStatus status, {bool asPlanned = false, List<String> choices = const []}) => _guard(meal.id!, () async {
        final date = ref.read(todayProvider);
        // Recorded now, so a pending "remind me later" for it is no longer needed.
        unawaited(ref.read(notifierProvider).cancel(laterIdFor(meal.id!)).catchError((_) {}));
        await ref.read(trackingRepositoryProvider).saveLog(LogDraft(
              date: date,
              status: status,
              planMealId: meal.id,
              asPlanned: asPlanned,
              items: [
                if (asPlanned)
                  LogItem(
                    name: meal.name,
                    nutrients: Nutrients(
                      calories: meal.shown.calories,
                      proteinG: meal.shown.proteinG,
                      carbsG: meal.shown.carbsG,
                      fatG: meal.shown.fatG,
                    ),
                    basis: meal.usesEstimate ? 'estimate' : 'plan',
                  ),
              ],
              choices: choices,
              name: meal.name,
              time: meal.effectiveTime,
            ));
        invalidateDay(ref, date);
      });

  Future<void> _undo(MealLog log) => _guard(log.planMealId ?? log.id, () async {
        await ref.read(trackingRepositoryProvider).deleteLog(log.id);
        invalidateDay(ref, log.date);
      });

  void _logDetails(PlanMeal? meal) {
    final q = {
      if (meal?.id != null) 'planMealId': meal!.id!,
      if (meal != null) 'name': meal.name,
      if (meal?.effectiveTime != null) 'time': meal!.effectiveTime!,
    };
    context.push(Uri(path: '/log', queryParameters: q.isEmpty ? null : q).toString());
  }

  Widget _actions(PlanMeal m, MealLog? log) {
    final t = AppLocalizations.of(context);
    if (_busyMeal == m.id) {
      return const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator());
    }
    if (log != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            LogStatusChip(key: Key('status_${m.id}'), status: log.status),
            if (log.status == LogStatus.eaten) Text(totalsLine(context, log.totals), style: Theme.of(context).textTheme.bodySmall),
            if (log.choices.isNotEmpty)
              Text(t.ateChoices(log.choices.join('، ')), key: Key('choices_${m.id}'), style: Theme.of(context).textTheme.bodySmall),
            if (log.status == LogStatus.later)
              TextButton(key: Key('recordNow_${m.id}'), onPressed: () => _logDetails(m), child: Text(t.recordNow)),
            TextButton(key: Key('undo_${m.id}'), onPressed: () => _undo(log), child: Text(t.undo)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            key: Key('ate_${m.id}'),
            style: compactButton,
            onPressed: () => _ateAsPlanned(m),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(t.ateAsPlanned),
          ),
          OutlinedButton.icon(
            key: Key('logDetails_${m.id}'),
            style: compactButton,
            onPressed: () => _logDetails(m),
            icon: const Icon(Icons.edit_note_rounded, size: 18),
            label: Text(t.logWhatIAte),
          ),
          TextButton.icon(
            key: Key('remindLater_${m.id}'),
            style: compactButton,
            onPressed: () => _remindLater(m),
            icon: const Icon(Icons.alarm_rounded, size: 18),
            label: Text(t.remindMeLater),
          ),
          TextButton.icon(
            key: Key('later_${m.id}'),
            style: compactButton,
            onPressed: () => _record(m, LogStatus.later),
            icon: const Icon(Icons.history_rounded, size: 18),
            label: Text(t.recordLater),
          ),
          TextButton.icon(
            key: Key('skip_${m.id}'),
            style: compactButton.copyWith(foregroundColor: WidgetStatePropertyAll(context.faint)),
            onPressed: () => _record(m, LogStatus.skipped),
            icon: const Icon(Icons.block_rounded, size: 18),
            label: Text(t.skipMeal),
          ),
          if (m.items.isNotEmpty)
            TextButton.icon(
              key: Key('swap_${m.id}'),
              style: compactButton,
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => SwapSheet(meal: m),
              ),
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: Text(t.swapFood),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final active = ref.watch(activePlanProvider);
    final date = ref.watch(todayProvider);
    final day = ref.watch(dayLogsProvider(date));

    Future<void> refresh() async {
      ref.invalidate(activePlanProvider);
      ref.invalidate(dayLogsProvider(date));
    }

    return Scaffold(
      appBar: AppBar(leading: const ShellLeading(), title: Text(t.scheduleTitle), actions: const [LanguageToggle()]),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('logExtraMeal'),
        onPressed: () => _logDetails(null),
        icon: const Icon(Icons.add),
        label: Text(t.logMeal),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: switch ((active, day)) {
            (AsyncValue(:final error?), _) || (_, AsyncValue(:final error?)) => ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(failureMessage(t, error)),
                  gap16,
                  OutlinedButton(onPressed: refresh, child: Text(t.retry)),
                ],
              ),
            (AsyncValue(hasValue: true, value: final plan), AsyncValue(value: final logs?)) => ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 96),
                children: [
                  Entrance(
                    index: 0,
                    child: GradientHero(
                      key: const Key('consumedCard'),
                      child: Row(
                        children: [
                          const IconBadge(Icons.local_fire_department_rounded, onDark: true, size: 26),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t.eatenToday, style: text.labelLarge?.copyWith(color: AppColors.cream200)),
                                const SizedBox(height: 6),
                                Text(
                                  totalsLine(context, logs.consumed),
                                  key: const Key('consumedLine'),
                                  style: text.titleMedium?.copyWith(color: AppColors.cream50),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IncompleteNote(count: logs.consumed.incompleteItems),
                  gap16,
                  if (plan == null)
                    EmptyState(
                      icon: Icons.event_note_rounded,
                      message: Text(t.noActivePlan, key: const Key('noActivePlan')),
                      action: FilledButton(style: compactButton, onPressed: () => context.push('/plans'), child: Text(t.goToPlans)),
                    )
                  else ...[
                    SectionTitle(planTitle(t, plan.title)),
                    if (plan.cycleDays > 1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Chip(
                              key: const Key('planDay'),
                              avatar: const Icon(Icons.calendar_view_week_rounded, size: 18),
                              label: Text(t.planDayOf(plan.dayOn(date), plan.cycleDays)),
                            ),
                            TextButton(
                              key: const Key('changeDay'),
                              onPressed: _busyMeal == null ? () => _pickDay(plan, date, plan.dayOn(date)) : null,
                              child: Text(t.changeDay),
                            ),
                          ],
                        ),
                      ),
                    for (final (i, m) in plan.scheduleFor(plan.dayOn(date)).indexed)
                      Entrance(index: i + 1, child: MealCard(
                        key: Key('schedule_${m.id}'),
                        meal: m,
                        subtitle: m.scheduledTime != null
                            ? Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Chip(label: Text(t.customTimeBadge), visualDensity: VisualDensity.compact),
                                  Text(t.planTimeLabel(fmtTime(context, m.time)), style: text.bodySmall),
                                  TextButton(
                                    key: Key('reset_${m.id}'),
                                    onPressed: _busyMeal == null ? () => _setTime(plan, m, null) : null,
                                    child: Text(t.resetTime),
                                  ),
                                ],
                              )
                            : null,
                        trailing: IconButton(
                          key: Key('editTime_${m.id}'),
                          tooltip: t.changeTime,
                          icon: const Icon(Icons.edit_calendar_outlined),
                          onPressed: _busyMeal == null ? () => _edit(plan, m) : null,
                        ),
                        footer: _actions(m, logs.forPlanMeal(m.id)),
                      )),
                    AppCard(color: context.softSurface.withValues(alpha: 0.5), child: PlanTotals(plan: plan, meals: plan.mealsForDay(plan.dayOn(date)))),
                  ],
                  if (logs.extra.isNotEmpty) ...[
                    gap16,
                    SectionTitle(t.extraMeals),
                    for (final l in logs.extra)
                      Card(
                        key: Key('extra_${l.id}'),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
                          leading: const IconBadge(Icons.restaurant_rounded),
                          title: Text('${l.name}${l.time != null ? ' · ${fmtTime(context, l.time)}' : ''}'),
                          subtitle: Text(totalsLine(context, l.totals)),
                          trailing: IconButton(
                            key: Key('deleteLog_${l.id}'),
                            tooltip: t.delete,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: _busyMeal == null ? () => _undo(l) : null,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }
}

/// Picks one option per plan item written as alternatives.
class _ChoicesSheet extends StatefulWidget {
  const _ChoicesSheet({required this.meal, required this.options});
  final String meal;
  final List<List<String>> options;

  @override
  State<_ChoicesSheet> createState() => _ChoicesSheetState();
}

class _ChoicesSheetState extends State<_ChoicesSheet> {
  late final List<String?> _picked = List.filled(widget.options.length, null);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            key: const Key('choicesSheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.whichDidYouEat(widget.meal), style: text.titleMedium),
              const SizedBox(height: 4),
              Text(t.choicesNote, style: text.bodySmall),
              for (final (i, opts) in widget.options.indexed) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final o in opts)
                      ChoiceChip(
                        key: Key('choice_${i}_$o'),
                        label: Text(o),
                        selected: _picked[i] == o,
                        onSelected: (_) => setState(() => _picked[i] = o),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('saveChoices'),
                  onPressed: () => Navigator.pop(context, [for (final p in _picked) ?p]),
                  child: Text(t.save),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
