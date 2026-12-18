import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/network/api_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../../report/presentation/report_screen.dart' show reportFontsProvider, reportSharerProvider;
import 'plan_pdf.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../../tracking/domain/tracking.dart';
import '../data/plans_repository.dart';
import '../domain/nutrition_plan.dart';
import 'plan_review_form.dart';
import 'plan_widgets.dart';
import 'plans_providers.dart';

class PlanDetailScreen extends ConsumerStatefulWidget {
  const PlanDetailScreen({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends ConsumerState<PlanDetailScreen> {
  static const _pollEvery = Duration(seconds: 3);
  static const _maxPolls = 120; // ~6 minutes
  Timer? _poll;
  int _polls = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(_pollEvery, (_) {
      final status = ref.read(planProvider(widget.planId)).value?.status;
      if (status == PlanStatus.extracting && _polls++ < _maxPolls) {
        ref.invalidate(planProvider(widget.planId));
      } else if (status != null && status != PlanStatus.extracting) {
        _poll?.cancel();
        ref.invalidate(plansListProvider);
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(PlansRepository repo) action) async {
    final t = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action(ref.read(plansRepositoryProvider));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final t = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(t.deleteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          TextButton(key: const Key('confirmDelete'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.delete)),
        ],
      ),
    );
    if (ok != true) return;
    await _run((repo) async {
      await repo.delete(widget.planId);
      invalidatePlans(ref);
      if (mounted) context.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final plan = ref.watch(planProvider(widget.planId));

    return Scaffold(
      appBar: AppBar(
        title: Text(plan.value?.status == PlanStatus.review ? t.reviewTitle : planTitle(t, plan.value?.title)),
        actions: [
          if (plan.value case final p? when !p.isActive && p.status != PlanStatus.extracting)
            IconButton(
              key: const Key('deletePlan'),
              tooltip: t.deletePlan,
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _delete,
            ),
        ],
      ),
      body: SafeArea(
        child: switch (plan) {
          AsyncValue(value: final p?) => switch (p.status) {
              PlanStatus.extracting => _Extracting(),
              PlanStatus.failed => _Failed(
                  plan: p,
                  busy: _busy,
                  onRetry: () => _run((repo) async {
                    await repo.retry(p.id);
                    ref.invalidate(planProvider(p.id));
                    _polls = 0;
                  }),
                ),
              PlanStatus.review => PlanReviewForm(
                  plan: p,
                  onConfirmed: (saved) {
                    invalidatePlans(ref, saved.id);
                  },
                ),
              PlanStatus.confirmed => _Confirmed(
                  plan: p,
                  busy: _busy,
                  onActivate: () => _run((repo) async {
                    await repo.activate(p.id, startDay: localDay(ref.read(clockProvider)()));
                    invalidatePlans(ref, p.id);
                  }),
                ),
            },
          AsyncValue(:final error?) => ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(failureMessage(t, error)),
                gap16,
                OutlinedButton(onPressed: () => ref.invalidate(planProvider(widget.planId)), child: Text(t.retry)),
              ],
            ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _Extracting extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          key: const Key('extracting'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(color: context.softAccent, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 40, child: CircularProgressIndicator(strokeWidth: 3.5)),
            ),
            const SizedBox(height: 24),
            Text(t.extractingTitle, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(t.extractingBody, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.plan, required this.busy, required this.onRetry});
  final NutritionPlan plan;
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        EmptyState(
          icon: Icons.error_outline_rounded,
          message: Column(
            children: [
              Text(t.failedTitle, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(extractionFailureMessage(t, plan.failureCode), key: const Key('failureMessage'), textAlign: TextAlign.center),
            ],
          ),
        ),
        if (plan.canRetry) SubmitButton(key: const Key('retryExtraction'), label: t.retry, busy: busy, onPressed: onRetry),
      ],
    );
  }
}

class _Confirmed extends ConsumerStatefulWidget {
  const _Confirmed({required this.plan, required this.busy, required this.onActivate});
  final NutritionPlan plan;
  final bool busy;
  final VoidCallback onActivate;

  @override
  ConsumerState<_Confirmed> createState() => _ConfirmedState();
}

class _ConfirmedState extends ConsumerState<_Confirmed> {
  int? _day;
  bool _estimating = false;
  String? _estimateError;
  bool _exporting = false;

  /// Branded PDF of the whole plan, handed to the share sheet (save to Files, WhatsApp, print).
  Future<void> _exportPdf() async {
    final t = AppLocalizations.of(context);
    setState(() => _exporting = true);
    try {
      // The printed plan is always Arabic, whatever the app language.
      final ar = lookupAppLocalizations(const Locale('ar'));
      final fonts = await ref.read(reportFontsProvider)(true);
      final logo = (await rootBundle.load('assets/brand/icon.png')).buffer.asUint8List();
      final bytes = await buildPlanPdf(widget.plan, ar, fonts, logo, DateTime.now());
      await ref.read(reportSharerProvider)(bytes, 'nutrimate-plan.pdf');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    // A plan's meals are estimated once, automatically, the first time it is opened.
    if (widget.plan.needsEstimate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _estimate());
    }
  }

  Future<void> _estimate() async {
    if (!mounted || _estimating) return;
    final t = AppLocalizations.of(context);
    setState(() {
      _estimating = true;
      _estimateError = null;
    });
    try {
      await ref.read(plansRepositoryProvider).estimate(widget.plan.id);
      if (!mounted) return;
      invalidatePlans(ref, widget.plan.id);
      ref.invalidate(activePlanProvider);
      ref.invalidate(dashboardProvider);
    } catch (e) {
      if (mounted) setState(() => _estimateError = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }

  Widget _estimateCard(AppLocalizations t) => AppCard(
        key: const Key('estimateCard'),
        child: _estimating
            ? Row(children: [
                const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Expanded(child: Text(t.estimatingPlan)),
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_estimateError ?? t.estimatePlanHint),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('estimatePlan'),
                    onPressed: _estimate,
                    icon: const Icon(Icons.auto_awesome_rounded),
                    label: Text(t.estimatePlanButton),
                  ),
                ],
              ),
      );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final plan = widget.plan;
    final busy = widget.busy;
    final weekly = plan.cycleDays > 1;
    // Opens on today's day of the plan.
    final day = (_day ?? plan.dayOn(ref.watch(todayProvider))).clamp(1, plan.cycleDays);
    final dayMeals = plan.mealsForDay(day);
    final sum = MacroTotals.shownSumOf(dayMeals);
    final kcal = plan.dailyTotals?.calories ?? sum.calories;
    final approx = plan.dailyTotals?.calories == null && dayMeals.any((m) => m.usesEstimate);
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
      children: [
        Entrance(
          index: 0,
          child: GradientHero(
            child: Row(
              children: [
                const IconBadge(Icons.description_rounded, onDark: true, size: 26),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(planTitle(t, plan.title), style: text.titleLarge?.copyWith(color: AppColors.cream50)),
                      const SizedBox(height: 4),
                      Text(
                        [if (weekly) t.planDays(plan.cycleDays), t.mealCount(dayMeals.length), if (kcal != null) '${approx ? '~' : ''}${t.kcalValue(fmtNum(context, kcal))}'].join(' · '),
                        style: text.bodyMedium?.copyWith(color: AppColors.cream200),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        gap16,
        if (plan.isActive)
          Row(
            children: [
              PlanStatusChip(status: plan.status, isActive: true),
              const Spacer(),
              TextButton.icon(
                key: const Key('openShopping'),
                onPressed: () => context.push('/shopping'),
                icon: const Icon(Icons.shopping_basket_rounded),
                label: Text(AppLocalizations.of(context).shoppingTitle),
              ),
            ],
          )
        else
          SubmitButton(key: const Key('setActive'), label: t.setActive, busy: busy, onPressed: widget.onActivate),
        gap16,
        if (plan.generated)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              key: const Key('aiPlanBanner'),
              color: context.softAccent,
              child: Row(children: [
                const Icon(Icons.auto_awesome_rounded, color: AppColors.accent),
                const SizedBox(width: 12),
                Expanded(child: Text(t.aiPlanBanner)),
              ]),
            ),
          ),
        OutlinedButton.icon(
          key: const Key('downloadPdf'),
          onPressed: _exporting ? null : _exportPdf,
          icon: _exporting
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.picture_as_pdf_rounded),
          label: Text(t.downloadPdf),
        ),
        gap16,
        PlanFlags(plan: plan, showWarnings: false),
        if (plan.needsEstimate || _estimating || _estimateError != null) _estimateCard(t),
        if (weekly) ...[
          SizedBox(
            height: 44,
            child: ListView(
              key: const Key('dayTabs'),
              scrollDirection: Axis.horizontal,
              children: [
                for (var n = 1; n <= plan.cycleDays; n++)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      key: Key('day_$n'),
                      label: Text(t.dayN(n)),
                      selected: n == day,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _day = n),
                    ),
                  ),
              ],
            ),
          ),
          gap16,
        ],
        // General instructions (e.g. "fruit before breakfast") apply to every day: shown first.
        if (weekly && plan.notes != null) _notes(plan.notes!),
        for (final (i, m) in dayMeals.indexed) Entrance(index: i + 1, child: MealCard(key: Key('detailMeal_${m.id}'), meal: m)),
        AppCard(color: context.softSurface.withValues(alpha: 0.5), child: PlanTotals(plan: plan, meals: dayMeals)),
        if (!weekly && plan.notes != null) _notes(plan.notes!),
      ],
    );
  }

  Widget _notes(String notes) => AppCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconBadge(Icons.sticky_note_2_rounded, size: 18),
            const SizedBox(width: 12),
            Expanded(child: Text(notes)),
          ],
        ),
      );
}
