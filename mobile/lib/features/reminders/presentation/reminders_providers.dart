import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/locale/locale_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../fasting/presentation/fasting_screen.dart';
import '../../nutrition_plans/domain/nutrition_plan.dart';
import '../../nutrition_plans/presentation/plans_providers.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/notifier.dart';
import '../domain/reminders.dart';

const _prefKey = 'reminder_settings';

class ReminderSettingsController extends Notifier<ReminderSettings> {
  @override
  ReminderSettings build() => ReminderSettings.decode(ref.watch(sharedPrefsProvider).getString(_prefKey));

  Future<void> save(ReminderSettings s) async {
    state = s;
    await ref.read(sharedPrefsProvider).setString(_prefKey, s.encode());
  }
}

final reminderSettingsProvider =
    NotifierProvider<ReminderSettingsController, ReminderSettings>(ReminderSettingsController.new);

final notificationsEnabledProvider = FutureProvider.autoDispose<bool>((ref) => ref.watch(notifierProvider).enabled());

/// Replaces the scheduled meal and water reminders with [list]. Calls run one
/// after another so overlapping syncs never interleave.
class ReminderApplier {
  ReminderApplier(this._notifier);
  final ReminderNotifier _notifier;
  Future<void> _queue = Future.value();

  Future<void> apply(List<PlannedReminder> list, AppLocalizations t) => _queue = _queue.then((_) async {
        try {
          for (final id in await _notifier.pendingIds()) {
            if (id >= mealIdBase && id < laterIdBase) await _notifier.cancel(id);
          }
          for (final r in list) {
            final (channel, channelName, title, body, route) = switch (r.kind) {
              ReminderKind.meal => ('meals', t.channelMeals, t.reminderMealTitle(r.mealName!), t.reminderMealBody(r.mealTime!), '/schedule'),
              ReminderKind.water => ('water', t.channelWater, t.reminderWaterTitle, t.reminderWaterBody, '/water'),
              ReminderKind.checkIn => ('weekly', t.channelWeekly, t.reminderCheckInTitle, t.reminderCheckInBody, '/body'),
              ReminderKind.newPlan => ('weekly', t.channelWeekly, t.reminderNewPlanTitle, t.reminderNewPlanBody, '/plans'),
            };
            await _notifier.schedule(id: r.id, at: r.at, channel: channel, channelName: channelName, title: title, body: body, route: route);
          }
        } catch (_) {
          // Reminders are best-effort; the next sync retries.
        }
      });
}

final reminderApplierProvider = Provider<ReminderApplier>((ref) => ReminderApplier(ref.watch(notifierProvider)));

/// Keeps device reminders in step with the settings, the active plan, today's
/// records and today's water. Watched by the signed-in shell.
final reminderSyncProvider = Provider.autoDispose<void>((ref) {
  final settings = ref.watch(reminderSettingsProvider);
  final locale = ref.watch(localeControllerProvider);
  final date = ref.watch(todayProvider);
  final plan = settings.mealsEnabled ? ref.watch(activePlanProvider) : const AsyncData(null);
  final logs = settings.mealsEnabled ? ref.watch(dayLogsProvider(date)).value : null;
  final water = settings.waterEnabled ? ref.watch(waterDayProvider(date)).value : null;
  final fast = settings.mealsEnabled ? ref.watch(fastingProvider).value?.current : null;
  if (plan.isLoading && !plan.hasValue) return;

  final active = plan.value;
  List<ReminderMeal> mealsOn(DateTime day) => [
        for (final m in active?.scheduleFor(active.dayOn(localDay(day))) ?? const <PlanMeal>[])
          if (m.id != null && m.effectiveTime != null) (id: m.id!, name: m.name, time: m.effectiveTime!),
      ];
  final list = skipDuringFast(planReminders(
    settings: settings,
    mealsOn: mealsOn,
    recordedToday: {for (final l in logs?.logs ?? const []) ?l.planMealId},
    waterGoalReachedToday: water?.goalMl != null && water!.totalMl >= water.goalMl!,
    now: ref.read(clockProvider)(),
  ), fast?.goalAt);
  unawaited(ref.read(reminderApplierProvider).apply(list, lookupAppLocalizations(locale)));
});
