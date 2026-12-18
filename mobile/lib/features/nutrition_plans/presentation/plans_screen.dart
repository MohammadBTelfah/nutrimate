import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../data/plan_file_picker.dart';
import '../data/plans_repository.dart';
import 'plan_widgets.dart';
import 'plans_providers.dart';

/// Plan history: every uploaded plan, newest first, with the active one marked.
class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key});

  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  bool _uploading = false;
  bool _generating = false;

  Future<void> _upload() async {
    final t = AppLocalizations.of(context);
    final source = await showModalBottomSheet<PlanFileSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('pickCamera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(t.uploadFromCamera),
              onTap: () => Navigator.pop(ctx, PlanFileSource.camera),
            ),
            ListTile(
              key: const Key('pickGallery'),
              leading: const Icon(Icons.image_outlined),
              title: Text(t.uploadFromGallery),
              onTap: () => Navigator.pop(ctx, PlanFileSource.gallery),
            ),
            ListTile(
              key: const Key('pickFile'),
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(t.uploadFromFile),
              onTap: () => Navigator.pop(ctx, PlanFileSource.file),
            ),
            ListTile(
              key: const Key('generatePlan'),
              leading: const Icon(Icons.auto_awesome_rounded),
              title: Text(t.generatePlan),
              subtitle: Text(t.generatePlanHint),
              onTap: () {
                Navigator.pop(ctx);
                _generate();
              },
            ),
            ListTile(
              key: const Key('manualEntry'),
              leading: const Icon(Icons.edit_note),
              title: Text(t.manualEntry),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/plans/new');
              },
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    final file = await ref.read(planFilePickerProvider).pick(source);
    if (file == null || !mounted) return;

    setState(() => _uploading = true);
    try {
      final plan = await ref.read(plansRepositoryProvider).upload(file.bytes, file.name);
      ref.invalidate(plansListProvider);
      if (mounted) context.push('/plans/${plan.id}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Asks first (it's a paid AI call that takes a minute), then opens the new plan.
  Future<void> _generate() async {
    final t = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.auto_awesome_rounded),
        title: Text(t.generatePlanTitle),
        content: Text(t.generatePlanBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          FilledButton(key: const Key('confirmGenerate'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.generatePlanGo)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _uploading = _generating = true);
    try {
      // The plan is written in Arabic, like the dietitian's.
      final id = await ref.read(plansRepositoryProvider).generate('ar');
      ref.invalidate(plansListProvider);
      if (mounted) context.push('/plans/$id');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _uploading = _generating = false);
    }
  }

  /// "Couldn't see your dietitian this week?" — the AI plan, one tap from the list.
  Widget _generateCard(AppLocalizations t) => GenerateCard(
        busy: _uploading,
        generating: _generating,
        onGenerate: _generate,
      );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final plans = ref.watch(plansListProvider);
    final df = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag());

    return Scaffold(
      appBar: AppBar(
        title: Text(t.plansTitle),
        actions: [
          IconButton(
            key: const Key('comparePlans'),
            tooltip: t.comparePlans,
            icon: const Icon(Icons.compare_arrows),
            onPressed: () => context.push('/plans/compare'),
          ),
          const LanguageToggle(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('uploadPlan'),
        onPressed: _uploading ? null : _upload,
        icon: _uploading
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
            : const Icon(Icons.upload_file),
        label: Text(_uploading ? t.working : t.addPlan),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(plansListProvider.future),
          child: plans.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(failureMessage(t, e)),
                gap16,
                OutlinedButton(onPressed: () => ref.invalidate(plansListProvider), child: Text(t.retry)),
              ],
            ),
            data: (list) => list.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      _generateCard(t),
                      gap16,
                      EmptyState(icon: Icons.description_rounded, message: Text(t.noPlansYet, key: const Key('noPlans'))),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 96),
                    itemCount: list.length + 1,
                    itemBuilder: (_, index) {
                      if (index == 0) return Padding(padding: const EdgeInsets.only(bottom: 12), child: _generateCard(t));
                      final i = index - 1;
                      final p = list[i];
                      return Entrance(index: i, child: Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          key: Key('plan_${p.id}'),
                          contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 10),
                          leading: IconBadge(Icons.description_rounded, tint: p.isActive ? AppColors.accent : context.muted),
                          titleTextStyle: Theme.of(context).textTheme.titleMedium,
                          title: Text(planTitle(t, p.title)),
                          subtitle: Text([
                            df.format(p.createdAt.toLocal()),
                            t.mealCount(p.mealCount),
                            if (!p.isActive && p.endedAt != null) t.planEndedOn(df.format(p.endedAt!.toLocal())),
                          ].join(' · ')),
                          trailing: PlanStatusChip(status: p.status, isActive: p.isActive),
                          onTap: () => context.push('/plans/${p.id}'),
                        ),
                      ));
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

/// The AI-plan card. While a plan is being written it shows a spinner on the button,
/// a pulsing sparkle, the step it's on, and a thin progress bar.
class GenerateCard extends StatefulWidget {
  const GenerateCard({super.key, required this.busy, required this.generating, required this.onGenerate});
  final bool busy;
  final bool generating;
  final VoidCallback onGenerate;

  @override
  State<GenerateCard> createState() => _GenerateCardState();
}

class _GenerateCardState extends State<GenerateCard> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  Timer? _ticker;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(GenerateCard old) {
    super.didUpdateWidget(old);
    if (old.generating != widget.generating) _sync();
  }

  void _sync() {
    _ticker?.cancel();
    _step = 0;
    if (widget.generating) {
      _pulse.repeat(reverse: true);
      // The steps are a rough guide to what the server is doing, not live progress.
      _ticker = Timer.periodic(const Duration(seconds: 4), (_) => setState(() => _step++));
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final calm = MediaQuery.of(context).disableAnimations;
    final steps = [t.generatingStep1, t.generatingStep2, t.generatingStep3, t.generatingStep4, t.generatingStep5];
    final on = widget.generating;
    final body = on ? steps[_step % steps.length] : t.generateCardBody;
    final fade = calm ? Duration.zero : const Duration(milliseconds: 350);

    return Card(
      key: const Key('generateCard'),
      color: AppColors.secondary,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.busy ? null : widget.onGenerate,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, child) => Transform.scale(
                  scale: 1 + 0.12 * Curves.easeInOut.transform(_pulse.value),
                  child: child,
                ),
                child: const IconBadge(Icons.auto_awesome_rounded, onDark: true),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AnimatedSwitcher(
                    duration: fade,
                    child: Text(on ? t.generatingTitle : t.generateCardTitle,
                        key: ValueKey(on), style: text.titleMedium?.copyWith(color: AppColors.cream50)),
                  ),
                  const SizedBox(height: 4),
                  AnimatedSwitcher(
                    duration: fade,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(anim),
                        child: child,
                      ),
                    ),
                    child: Text(body,
                        key: ValueKey(body), style: text.bodySmall?.copyWith(color: AppColors.cream200)),
                  ),
                ]),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('generateCardGo'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.cream50,
                  // Keep the button visible (not greyed out) while it works.
                  disabledBackgroundColor: AppColors.accent.withValues(alpha: on ? 0.85 : 0.4),
                  disabledForegroundColor: AppColors.cream50,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: widget.busy ? null : widget.onGenerate,
                child: AnimatedSize(
                  duration: fade,
                  child: on
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          const SizedBox.square(
                            key: Key('generateSpinner'),
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.cream50),
                          ),
                          const SizedBox(width: 10),
                          Text(t.working),
                        ])
                      : Text(t.generatePlanGo),
                ),
              ),
            ]),
          ),
          AnimatedOpacity(
            opacity: on ? 1 : 0,
            duration: fade,
            child: LinearProgressIndicator(
              minHeight: 3,
              color: AppColors.accent,
              backgroundColor: AppColors.cream50.withValues(alpha: 0.08),
              value: on ? null : 0,
            ),
          ),
        ]),
      ),
    );
  }
}
