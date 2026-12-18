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
    setState(() => _uploading = true);
    try {
      // The plan is written in Arabic, like the dietitian's.
      final id = await ref.read(plansRepositoryProvider).generate('ar');
      ref.invalidate(plansListProvider);
      if (mounted) context.push('/plans/$id');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// "Couldn't see your dietitian this week?" — the AI plan, one tap from the list.
  Widget _generateCard(AppLocalizations t) => Card(
        key: const Key('generateCard'),
        color: AppColors.secondary,
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _uploading ? null : _generate,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const IconBadge(Icons.auto_awesome_rounded, onDark: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.generateCardTitle, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.cream50)),
                  const SizedBox(height: 4),
                  Text(t.generateCardBody, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.cream200)),
                ]),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('generateCardGo'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.accent, minimumSize: const Size(0, 44)),
                onPressed: _uploading ? null : _generate,
                child: Text(t.generatePlanGo),
              ),
            ]),
          ),
        ),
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
