import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../nutrition_plans/data/plan_file_picker.dart';
import '../data/body_reports_repository.dart';
import '../domain/body_report.dart';
import 'body_providers.dart';
import 'body_widgets.dart';
import 'composition_trend.dart';
import 'progress_chart.dart';

/// Visit history (newest first) with a progress chart.
class BodyReportsScreen extends ConsumerStatefulWidget {
  const BodyReportsScreen({super.key});

  @override
  ConsumerState<BodyReportsScreen> createState() => _BodyReportsScreenState();
}

class _BodyReportsScreenState extends ConsumerState<BodyReportsScreen> {
  bool _uploading = false;

  Future<void> _add() async {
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
              key: const Key('manualEntry'),
              leading: const Icon(Icons.edit_note),
              title: Text(t.manualEntry),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/body/new');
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
      final r = await ref.read(bodyReportsRepositoryProvider).upload(file.bytes, file.name);
      ref.invalidate(reportsListProvider);
      if (mounted) context.push('/body/${r.id}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final reports = ref.watch(reportsListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.bodyTitle),
        actions: [
          IconButton(
            key: const Key('compareVisits'),
            tooltip: t.compareVisits,
            icon: const Icon(Icons.compare_arrows),
            onPressed: () => context.push('/body/compare'),
          ),
          const LanguageToggle(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addReport'),
        onPressed: _uploading ? null : _add,
        icon: _uploading
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
            : const Icon(Icons.add),
        label: Text(_uploading ? t.uploading : t.addReport),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(reportsListProvider.future),
          child: reports.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(failureMessage(t, e)),
                gap16,
                OutlinedButton(onPressed: () => ref.invalidate(reportsListProvider), child: Text(t.retry)),
              ],
            ),
            data: (list) => list.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [EmptyState(icon: Icons.monitor_weight_rounded, message: Text(t.noReportsYet, key: const Key('noReports')))],
                  )
                : ListView(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 96),
                    children: [
                      Entrance(index: 0, child: AppCard(child: ProgressChart(visits: chronological(list)))),
                      if (chronological(list).where((v) => v.metric('weight') != null).length >= 2)
                        Entrance(index: 0, child: AppCard(child: CompositionTrend(visits: chronological(list)))),
                      for (final (i, r) in list.indexed)
                        Entrance(index: i + 1, child: Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            key: Key('report_${r.id}'),
                            contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 10),
                            leading: IconBadge(Icons.monitor_weight_rounded, tint: context.muted),
                            titleTextStyle: Theme.of(context).textTheme.titleMedium,
                            title: Text(fmtVisitDate(context, r.visitDate)),
                            subtitle: Text([
                              if (r.metric('weight') case final w?) fmtValue(context, w.value, w.unit),
                              if (r.metric('bodyFatPercent') case final f?) fmtValue(context, f.value, f.unit),
                              if (r.device != null) r.device!,
                            ].join(' · ')),
                            trailing: r.status == ReportStatus.confirmed ? null : ReportStatusChip(status: r.status),
                            onTap: () => context.push('/body/${r.id}'),
                          ),
                        )),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
