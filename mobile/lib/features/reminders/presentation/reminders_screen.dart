import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../../nutrition_plans/presentation/plans_providers.dart';
import '../data/notifier.dart';
import '../domain/reminders.dart';
import 'reminders_providers.dart';

/// Meal, water and quiet-hour reminder settings for this device.
class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  Future<bool> _permit(BuildContext context, WidgetRef ref) async {
    final t = AppLocalizations.of(context);
    final ok = await ref.read(notifierProvider).ensurePermission();
    ref.invalidate(notificationsEnabledProvider);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.notifDenied)));
    }
    return ok;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final s = ref.watch(reminderSettingsProvider);
    final ctrl = ref.read(reminderSettingsProvider.notifier);
    final enabled = ref.watch(notificationsEnabledProvider).value;
    final hasPlan = ref.watch(activePlanProvider).value != null;

    Future<void> pickTime(String current, ReminderSettings Function(String) apply) async {
      final p = await showTimePicker(context: context, initialTime: parseHhmm(current) ?? const TimeOfDay(hour: 9, minute: 0));
      if (p != null) await ctrl.save(apply(toHhmm(p)));
    }

    Widget timeTile(String key, String label, String value, ReminderSettings Function(String) apply) => Expanded(
          child: OutlinedButton(
            key: Key(key),
            style: compactButton,
            onPressed: () => pickTime(value, apply),
            child: Text('$label ${fmtTime(context, value)}'),
          ),
        );

    Widget toggle(String key, IconData icon, String title, String note, bool value, ValueChanged<bool> on) => MergeSemantics(
          child: InkWell(
            canRequestFocus: false,
            onTap: () => on(!value),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(icon),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.titleMedium),
                      const SizedBox(height: 2),
                      Text(note, style: text.bodySmall?.copyWith(color: context.muted)),
                    ],
                  ),
                ),
                Switch(key: Key(key), value: value, onChanged: on),
              ],
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(t.remindersTitle), actions: const [LanguageToggle()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
          children: [
            if (enabled == false)
              Entrance(
                index: 0,
                child: AppCard(
                  key: const Key('notifWarning'),
                  color: context.softAccent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.notifOff),
                      const SizedBox(height: 8),
                      FilledButton(
                        key: const Key('allowNotifications'),
                        style: compactButton,
                        onPressed: () => _permit(context, ref),
                        child: Text(t.allowNotifications),
                      ),
                    ],
                  ),
                ),
              ),
            Entrance(
              index: 1,
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    toggle('mealReminders', Icons.restaurant_rounded, t.mealRemindersTitle, t.mealRemindersNote, s.mealsEnabled,
                        (v) async {
                      if (v && !await _permit(context, ref)) return;
                      await ctrl.save(s.copyWith(mealsEnabled: v));
                    }),
                    if (s.mealsEnabled) ...[
                      if (!hasPlan) ...[
                        const SizedBox(height: 8),
                        Text(t.noPlanForReminders, key: const Key('noPlanForReminders'), style: text.bodySmall),
                      ],
                      const SizedBox(height: 12),
                      Text(t.remindWhen, style: text.labelLarge),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final n in ReminderSettings.leadOptions)
                            ChoiceChip(
                              key: Key('lead_$n'),
                              label: Text(n == 0 ? t.atMealTime : t.minutesBefore(n)),
                              selected: s.mealLeadMinutes == n,
                              showCheckmark: false,
                              onSelected: (_) => ctrl.save(s.copyWith(mealLeadMinutes: n)),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Entrance(
              index: 2,
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    toggle('waterReminders', Icons.water_drop_rounded, t.waterRemindersTitle, t.waterRemindersNote, s.waterEnabled,
                        (v) async {
                      if (v && !await _permit(context, ref)) return;
                      await ctrl.save(s.copyWith(waterEnabled: v));
                    }),
                    if (s.waterEnabled) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          timeTile('waterStart', t.fromLabel, s.waterStart, (v) => s.copyWith(waterStart: v)),
                          const SizedBox(width: 8),
                          timeTile('waterEnd', t.toLabel, s.waterEnd, (v) => s.copyWith(waterEnd: v)),
                        ],
                      ),
                      if (minutesOf(s.waterStart)! > minutesOf(s.waterEnd)!) ...[
                        const SizedBox(height: 6),
                        Text(t.waterRangeInvalid, key: const Key('waterRangeInvalid'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ],
                      const SizedBox(height: 12),
                      Text(t.everyLabel, style: text.labelLarge),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final n in ReminderSettings.everyOptions)
                            ChoiceChip(
                              key: Key('every_$n'),
                              label: Text(t.minutesShort(n)),
                              selected: s.waterEveryMinutes == n,
                              showCheckmark: false,
                              onSelected: (_) => ctrl.save(s.copyWith(waterEveryMinutes: n)),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Entrance(
              index: 3,
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    toggle('weeklyReminders', Icons.event_repeat_rounded, t.weeklyRemindersTitle, t.weeklyRemindersNote, s.weeklyEnabled,
                        (v) async {
                      if (v && !await _permit(context, ref)) return;
                      await ctrl.save(s.copyWith(weeklyEnabled: v));
                    }),
                    if (s.weeklyEnabled) ...[
                      const SizedBox(height: 12),
                      Text(t.weeklyDayLabel, style: text.labelLarge),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final wd in const [6, 7, 1, 2, 3, 4, 5])
                            ChoiceChip(
                              key: Key('weekday_$wd'),
                              // 2024-01-01 was a Monday, so day wd of that week has weekday wd.
                              label: Text(DateFormat.E(Localizations.localeOf(context).toLanguageTag()).format(DateTime(2024, 1, wd))),
                              selected: s.weeklyDay == wd,
                              showCheckmark: false,
                              onSelected: (_) => ctrl.save(s.copyWith(weeklyDay: wd)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(children: [timeTile('weeklyTime', t.weeklyTimeLabel, s.weeklyTime, (v) => s.copyWith(weeklyTime: v))]),
                    ],
                  ],
                ),
              ),
            ),
            Entrance(
              index: 4,
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    toggle('quietHours', Icons.bedtime_rounded, t.quietHoursTitle, t.quietHoursNote, s.quietEnabled,
                        (v) => ctrl.save(s.copyWith(quietEnabled: v))),
                    if (s.quietEnabled) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          timeTile('quietStart', t.fromLabel, s.quietStart, (v) => s.copyWith(quietStart: v)),
                          const SizedBox(width: 8),
                          timeTile('quietEnd', t.toLabel, s.quietEnd, (v) => s.copyWith(quietEnd: v)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Text(t.remindersFooter, style: text.bodySmall?.copyWith(color: context.muted)),
          ],
        ),
      ),
    );
  }
}
