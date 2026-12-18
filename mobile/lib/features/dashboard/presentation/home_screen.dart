import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_shell.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../body_composition/presentation/body_widgets.dart';
import '../../fasting/domain/fast.dart';
import '../../fasting/presentation/fasting_screen.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../../profile/presentation/profile_controller.dart';
import '../../profile/presentation/profile_labels.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../../tracking/presentation/tracking_widgets.dart';

/// Daily dashboard. Every number comes from the user's own records; targets
/// are labelled as estimates and planned values are never counted as eaten.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final bundle = ref.watch(profileControllerProvider).value;
    if (bundle == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final p = bundle.profile;
    final e = bundle.estimates;
    final dash = ref.watch(dashboardProvider);
    final d = dash.value;
    final tag = Localizations.localeOf(context).toLanguageTag();
    final nf = NumberFormat.decimalPattern(tag);
    final n1 = NumberFormat('#,##0.#', tag);
    final text = Theme.of(context).textTheme;
    String kcal(num v) => t.kcalValue(nf.format(v.round()));
    String g(num v) => t.gramsValue(nf.format(v.round()));
    final today = ref.watch(clockProvider)();

    final children = <Widget>[
      Text(t.helloName(p.fullName.split(' ').first), style: text.headlineMedium),
      const SizedBox(height: 2),
      Text(DateFormat.MMMMEEEEd(tag).format(today), style: text.bodyMedium?.copyWith(color: context.faint)),
      const SizedBox(height: 20),
      _CalorieHero(
        target: d?.targets?.calories ?? e.calorieTargetKcal.toDouble(),
        label: [
          d?.targetFromPlan == true ? t.planDailyTarget : t.calorieTarget,
          if (d?.targetIsEstimate ?? true) t.estimateBadge,
        ].join(' · '),
        consumed: d?.consumed.calories,
        remaining: d?.remainingCalories,
        kcal: kcal,
        nf: nf,
        // Hidden when the plan gives no calories at all (a 0 would be misleading).
        planned: d?.planned == null || d!.planned!.calories <= 0
            ? null
            : d.plannedEstimated
                ? t.plannedTodayEstimated(kcal(d.planned!.calories))
                : t.plannedToday(kcal(d.planned!.calories)),
      ),
      if (ref.watch(fastingProvider).value case final f?)
        if (fastingStatus(f, today) case final s?)
          _FastingStrip(fasting: s.fasting, until: DateFormat.jm(tag).format(s.until)),
      if (d != null) IncompleteNote(count: d.consumed.incompleteItems),
      if (dash case AsyncValue(:final error?, hasValue: false))
        _Panel(
          child: Column(
            children: [
              Text(failureMessage(t, error), key: const Key('dashboardError')),
              TextButton(onPressed: () => ref.invalidate(dashboardProvider), child: Text(t.retry)),
            ],
          ),
        ),
      _QuickActions(t: t),
      if (d != null) ...[
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.macrosTitle, style: text.titleMedium),
              const SizedBox(height: 12),
              for (final (label, eaten, target, color) in [
                (t.protein, d.consumed.proteinG, d.targets?.proteinG ?? e.macros.proteinG, AppColors.accent),
                (t.carbs, d.consumed.carbsG, d.targets?.carbsG ?? e.macros.carbsG, context.muted),
                (t.fat, d.consumed.fatG, d.targets?.fatG ?? e.macros.fatG, AppColors.green300),
              ])
                _MacroBar(label: label, value: '${nf.format(eaten.round())} / ${g(target)}', ratio: target == 0 ? 0 : eaten / target, color: color),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _StatTile(
                key: const Key('mealsTile'),
                icon: Icons.restaurant_rounded,
                tint: AppColors.accent,
                label: t.mealsDone,
                value: d.plannedMeals == 0 ? nf.format(d.eaten) : '${d.eatenPlanned} / ${d.plannedMeals}',
                ratio: d.plannedMeals == 0 ? null : d.eatenPlanned / d.plannedMeals,
                onTap: () => context.go('/schedule'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                key: const Key('waterTile'),
                icon: Icons.water_drop_rounded,
                tint: const Color(0xFF2E7DAF),
                label: t.waterTitle,
                value: d.waterGoalMl == null
                    ? t.mlValue(nf.format(d.waterMl))
                    : '${nf.format(d.waterMl)} / ${t.mlValue(nf.format(d.waterGoalMl))}',
                ratio: d.waterGoalMl == null ? null : d.waterMl / d.waterGoalMl!,
                onTap: () => context.go('/water'),
              ),
            ),
          ],
        ),
        if (ref.watch(adherenceProvider).value case final a? when a.countedDays > 0) _AdherenceCard(a: a),
        if (d.upcoming != null)
          _StatTile(
            key: const Key('upcomingMeal'),
            icon: Icons.schedule_rounded,
            tint: AppColors.accent,
            label: t.upcomingMeal,
            value: '${d.upcoming!.name} · ${fmtTime(context, d.upcoming!.time)}',
            onTap: () => context.go('/schedule'),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _StatTile(
                key: const Key('currentWeight'),
                icon: Icons.monitor_weight_rounded,
                tint: context.muted,
                label: switch (d.weightSource) {
                  'body-report' => t.weightFromReport,
                  'measurement' => t.weightFromEntry,
                  _ => t.currentWeight,
                },
                value: t.kgValue(n1.format(d.weightKg ?? p.weightKg)),
                onTap: () => context.go('/progress'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                icon: Icons.flag_rounded,
                tint: AppColors.accent,
                label: t.targetWeight,
                value: t.kgValue(n1.format(d.targetWeightKg ?? p.targetWeightKg)),
              ),
            ),
          ],
        ),
        if (d.latestBody case final b?)
          _StatTile(
            key: const Key('latestBody'),
            icon: Icons.insights_rounded,
            tint: context.muted,
            label: '${t.latestBody} · ${fmtVisitDate(context, b.visitDate == null ? null : DateTime.parse(b.visitDate!))}',
            value: [
              if (b.weight != null) fmtValue(context, b.weight!, 'kg'),
              if (b.bodyFatPercent != null) '${t.mBodyFatPercent} ${fmtValue(context, b.bodyFatPercent!, '%')}',
              if (b.muscle != null) '${t.mSkeletalMuscleMass} ${fmtValue(context, b.muscle!, 'kg')}',
            ].join(' · '),
            onTap: () => context.push('/body/${b.id}'),
          ),
        _Panel(
          color: context.softAccent.withValues(alpha: 0.55),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.auto_awesome_rounded, color: AppColors.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.dailySummary, style: text.titleMedium),
                    const SizedBox(height: 4),
                    Text(dailySummary(t, d, kcal), key: const Key('dailySummary')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      Text(
        '${t.bmi}: ${n1.format(e.bmi)} (${t.bmiLabel(e.bmiCategory)}) · ${t.bmr}: ${kcal(e.bmrKcal)} · ${t.tdee}: ${kcal(e.tdeeKcal)}',
        style: text.bodySmall,
      ),
      Text(t.estimatesDisclaimer, style: text.bodySmall?.copyWith(color: context.faint)),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          key: const Key('editProfile'),
          onPressed: () => context.push('/profile/edit'),
          icon: const Icon(Icons.edit_outlined),
          label: Text(t.editProfile),
        ),
      ),
    ];

    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Scaffold(
      appBar: AppBar(leading: const ShellLeading(), actions: const [LanguageToggle()]),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.accent,
          onRefresh: () async {
            ref.invalidate(dashboardProvider);
            ref.invalidate(profileControllerProvider);
            await ref.read(profileControllerProvider.future);
          },
          child: ListView.separated(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 32),
            itemCount: children.length,
            separatorBuilder: (_, i) => SizedBox(height: i < 2 ? 0 : 12),
            itemBuilder: (_, i) => reduceMotion
                ? children[i]
                : children[i]
                    .animate(delay: (40 * math.min(i, 10)).ms)
                    .fadeIn(duration: 420.ms, curve: Curves.easeOutCubic)
                    .slideY(begin: 0.12, end: 0, duration: 520.ms, curve: Curves.easeOutCubic),
          ),
        ),
      ),
    );
  }
}

/// Plain description of the day from the recorded numbers only.
String dailySummary(AppLocalizations t, Dashboard d, String Function(num) kcal) {
  final parts = <String>[
    if (d.eaten == 0 && d.skipped == 0 && d.later == 0) t.summaryNothingYet else t.summaryMeals(d.eaten, d.skipped),
    if (d.later > 0) t.summaryLater(d.later),
    if (d.remainingCalories != null && d.eaten > 0)
      d.remainingCalories! >= 0 ? t.summaryUnder(kcal(d.remainingCalories!)) : t.summaryOver(kcal(-d.remainingCalories!)),
    if (d.waterGoalMl != null && d.waterMl >= d.waterGoalMl!) t.summaryWaterGoal,
  ];
  return parts.join(' ');
}

/// One line under the hero: fasting until … / eating window open until … . Opens the timer.
class _AdherenceCard extends StatelessWidget {
  const _AdherenceCard({required this.a});
  final Adherence a;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final tag = Localizations.localeOf(context).toLanguageTag();
    return _Panel(
      key: const Key('adherenceCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(t.adherenceTitle, style: text.titleMedium)),
              if (a.streak > 0)
                Container(
                  key: const Key('streakChip'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.local_fire_department_rounded, size: 16, color: AppColors.accent),
                      const SizedBox(width: 4),
                      Text(t.streakDays(a.streak), style: text.labelMedium?.copyWith(color: AppColors.accent)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            t.adherenceSummary(a.onPlanDays, a.countedDays, a.percent ?? 0),
            key: const Key('adherenceSummary'),
            style: text.bodyMedium?.copyWith(color: context.faint),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final d in a.days)
                Column(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: d.ratio == null
                            ? context.softSurface
                            : d.onPlan
                                ? (context.isDark ? AppColors.green300 : AppColors.secondary)
                                : AppColors.accent.withValues(alpha: 0.25 + 0.5 * d.ratio!),
                      ),
                      child: d.onPlan ? const Icon(Icons.check_rounded, size: 16, color: AppColors.cream50) : null,
                    ),
                    const SizedBox(height: 4),
                    Text(DateFormat.E(tag).format(DateTime.parse(d.date)), style: text.labelSmall),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FastingStrip extends StatelessWidget {
  const _FastingStrip({required this.fasting, required this.until});
  final bool fasting;
  final String until;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: fasting ? context.softAccent : context.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: const Key('fastingStrip'),
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push('/fasting'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(fasting ? Icons.timer_rounded : Icons.restaurant_rounded, color: fasting ? AppColors.accent : context.strong),
                const SizedBox(width: 12),
                Expanded(child: Text(fasting ? t.fastingUntil(until) : t.eatingWindowUntil(until))),
                const Icon(Icons.chevron_right_rounded, color: AppColors.green300),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalorieHero extends StatelessWidget {
  const _CalorieHero({
    required this.target,
    required this.label,
    required this.consumed,
    required this.remaining,
    required this.kcal,
    required this.nf,
    this.planned,
  });
  final double target;
  final String label;
  final double? consumed;
  final double? remaining;
  final String Function(num) kcal;
  final NumberFormat nf;
  final String? planned;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    const on = AppColors.cream50;
    final ratio = consumed == null || target == 0 ? 0.0 : consumed! / target;
    final over = (remaining ?? 0) < 0;

    return Container(
      key: const Key('calorieTarget'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [AppColors.green700, AppColors.secondary],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 128,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ratio),
                  duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 1200),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, child) => CustomPaint(painter: _RingPainter(v, over: over), child: child),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CountUp(
                          value: (remaining ?? target).abs(),
                          format: (v) => nf.format(v.round()),
                          style: text.headlineSmall?.copyWith(color: on),
                        ),
                        Text(over ? t.overLabel : t.leftLabel, style: text.labelSmall?.copyWith(color: AppColors.cream200)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text.labelMedium?.copyWith(color: AppColors.cream200)),
                    const SizedBox(height: 6),
                    CountUp(value: target, format: kcal, style: text.headlineSmall?.copyWith(color: on)),
                    if (consumed != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        [
                          t.consumedValue(kcal(consumed!)),
                          if (remaining != null)
                            remaining! >= 0 ? t.remainingValue(kcal(remaining!)) : t.overValue(kcal(-remaining!)),
                        ].join(' · '),
                        key: const Key('calorieProgress'),
                        style: text.bodyMedium?.copyWith(color: on),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (planned != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: on.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  const Icon(Icons.event_note_rounded, size: 18, color: AppColors.accent100),
                  const SizedBox(width: 8),
                  Expanded(child: Text(planned!, key: const Key('plannedLine'), style: text.bodySmall?.copyWith(color: on))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, {required this.over});
  final double value;
  final bool over;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    canvas.drawArc(arc, 0, math.pi * 2, false,
        Paint()
          ..color = AppColors.cream50.withValues(alpha: 0.15)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke);
    if (value <= 0) return;
    canvas.drawArc(
      arc,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0, 1),
      false,
      Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: math.pi * 1.5,
          colors: over ? const [Color(0xFFFF8A65), AppColors.error] : const [AppColors.accent100, AppColors.accent],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.over != over;
}

class _Panel extends StatelessWidget {
  const _Panel({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        child: Padding(padding: const EdgeInsets.all(18), child: child),
      );
}

class _MacroBar extends StatelessWidget {
  const _MacroBar({required this.label, required this.value, required this.ratio, required this.color});
  final String label, value;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
              Text(value, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          _AnimatedBar(ratio: ratio, color: color),
        ],
      ),
    );
  }
}

class _AnimatedBar extends StatelessWidget {
  const _AnimatedBar({required this.ratio, required this.color});
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: ratio.clamp(0, 1).toDouble()),
          duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => LinearProgressIndicator(
            value: v,
            minHeight: 8,
            color: color,
            backgroundColor: context.softSurface,
          ),
        ),
      );
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.icon,
    required this.tint,
    required this.label,
    required this.value,
    this.ratio,
    this.onTap,
  });
  final IconData icon;
  final Color tint;
  final String label, value;
  final double? ratio;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                    child: Icon(icon, size: 20, color: tint),
                  ),
                  const Spacer(),
                  if (onTap != null) Icon(Icons.chevron_right_rounded, color: AppColors.green300, textDirection: Directionality.of(context)),
                ],
              ),
              const SizedBox(height: 12),
              Text(label, style: text.labelMedium),
              const SizedBox(height: 4),
              Text(value, style: text.titleMedium),
              if (ratio != null) ...[
                const SizedBox(height: 10),
                _AnimatedBar(ratio: ratio!, color: tint),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

const _tabs = {'/schedule', '/water', '/progress'};

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.t});
  final AppLocalizations t;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget action(String key, IconData icon, String label, String path, Color tint) => Expanded(
          child: Card(
            key: Key(key),
            child: InkWell(
              // Main sections are tabs: switch tab; other sections open on top.
              onTap: () => _tabs.contains(path) ? context.go(path) : context.push(path),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                child: Column(
                  children: [
                    CircleAvatar(radius: 22, backgroundColor: tint.withValues(alpha: 0.14), child: Icon(icon, color: tint)),
                    const SizedBox(height: 8),
                    Text(label, maxLines: 2, textAlign: TextAlign.center, style: text.labelMedium?.copyWith(height: 1.2)),
                  ],
                ),
              ),
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const Key('openSchedule'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.onAccent),
          onPressed: () => context.go('/schedule'),
          icon: const Icon(Icons.restaurant_menu_rounded),
          label: Text(t.todaySchedule),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            action('openWater', Icons.water_drop_rounded, t.waterTitle, '/water', const Color(0xFF2E7DAF)),
            const SizedBox(width: 8),
            action('openProgress', Icons.show_chart_rounded, t.openProgress, '/progress', AppColors.accent),
            const SizedBox(width: 8),
            action('openPlans', Icons.description_rounded, t.myPlans, '/plans', context.muted),
            const SizedBox(width: 8),
            action('openBody', Icons.monitor_weight_rounded, t.openBody, '/body', context.muted),
          ],
        ),
      ],
    );
  }
}
