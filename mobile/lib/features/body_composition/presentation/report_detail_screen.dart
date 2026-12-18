import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../data/body_reports_repository.dart';
import '../domain/body_report.dart';
import 'body_providers.dart';
import 'body_widgets.dart';
import 'visit_explain.dart';
import 'report_form.dart';

/// Opens the original report through a short-lived signed URL.
class ViewOriginalButton extends ConsumerWidget {
  const ViewOriginalButton({super.key, required this.reportId});
  final String reportId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    return OutlinedButton.icon(
      key: const Key('viewOriginal'),
      icon: const Icon(Icons.open_in_new),
      label: Text(t.viewOriginal),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        try {
          final url = await ref.read(bodyReportsRepositoryProvider).fileUrl(reportId);
          if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
            messenger.showSnackBar(SnackBar(content: Text(t.errUnknown)));
          }
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
        }
      },
    );
  }
}

class ReportDetailScreen extends ConsumerStatefulWidget {
  const ReportDetailScreen({super.key, required this.reportId});
  final String reportId;

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  static const _maxPolls = 120;
  Timer? _poll;
  int _polls = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      final status = ref.read(reportProvider(widget.reportId)).value?.status;
      if (status == ReportStatus.extracting && _polls++ < _maxPolls) {
        ref.invalidate(reportProvider(widget.reportId));
      } else if (status != null && status != ReportStatus.extracting) {
        _poll?.cancel();
        ref.invalidate(reportsListProvider);
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(BodyReportsRepository repo) action) async {
    final t = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action(ref.read(bodyReportsRepositoryProvider));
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
        content: Text(t.deleteReportConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          TextButton(key: const Key('confirmDelete'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.delete)),
        ],
      ),
    );
    if (ok != true) return;
    await _run((repo) async {
      await repo.delete(widget.reportId);
      invalidateReports(ref);
      if (mounted) context.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final report = ref.watch(reportProvider(widget.reportId));

    return Scaffold(
      appBar: AppBar(
        title: Text(switch (report.value) {
          BodyReport(status: ReportStatus.review) => t.reviewReportTitle,
          final BodyReport r => fmtVisitDate(context, r.visitDate),
          null => t.bodyTitle,
        }),
        actions: [
          if (report.value case final r? when r.status != ReportStatus.extracting)
            IconButton(
              key: const Key('deleteReport'),
              tooltip: t.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _delete,
            ),
        ],
      ),
      body: SafeArea(
        child: switch (report) {
          AsyncValue(value: final r?) => switch (r.status) {
              ReportStatus.extracting => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      key: const Key('extracting'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 24),
                        Text(t.readingReport, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        Text(t.extractingBody, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
              ReportStatus.failed => ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(t.reportFailedTitle, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(reportFailureMessage(t, r.failureCode), key: const Key('failureMessage')),
                    const SizedBox(height: 24),
                    if (r.canRetry)
                      SubmitButton(
                        key: const Key('retryExtraction'),
                        label: t.retry,
                        busy: _busy,
                        onPressed: () => _run((repo) async {
                          await repo.retry(r.id);
                          ref.invalidate(reportProvider(r.id));
                          _polls = 0;
                        }),
                      ),
                  ],
                ),
              ReportStatus.review => ReportForm(
                  report: r,
                  intro: t.reviewReportIntro,
                  header: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (r.hasFile) ViewOriginalButton(reportId: r.id),
                      for (final w in r.aiWarnings)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline, size: 18, color: Theme.of(context).colorScheme.tertiary),
                              const SizedBox(width: 8),
                              Expanded(child: Text(warningText(t, w))),
                            ],
                          ),
                        ),
                    ],
                  ),
                  submit: (repo, draft) => repo.confirm(r.id, draft),
                  onSaved: (saved) {
                    showWeightUpdated(context, saved);
                    invalidateReports(ref, saved.id);
                  },
                ),
              ReportStatus.confirmed => ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
                  children: [
                    Entrance(
                      index: 0,
                      child: GradientHero(
                        child: Row(
                          children: [
                            const IconBadge(Icons.monitor_weight_rounded, onDark: true, size: 26),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(fmtVisitDate(context, r.visitDate),
                                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.cream50)),
                                  if (r.device != null)
                                    Text('${t.deviceLabel}: ${r.device}',
                                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.cream200)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    gap16,
                    Entrance(index: 1, child: ReportSections(measurements: r.measurements)),
                    ...switch (ref.watch(reportsListProvider).value) {
                      final all? => () {
                          final prev = previousVisit(all, r);
                          return [
                            if (prev != null) VisitChanges(current: r, previous: prev),
                            ReportExplanationCard(report: r, previousId: prev?.id, autoLoad: isLatestVisit(all, r)),
                          ];
                        }(),
                      null => const <Widget>[],
                    },
                    if (r.corrections.isNotEmpty) ...[
                      SectionTitle(t.correctionsTitle),
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final c in r.corrections)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '${metricName(t, c.key, c.label)}: '
                                  '${c.from == null ? '—' : fmtValue(context, c.from!)} → ${c.to == null ? '—' : fmtValue(context, c.to!)}',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (r.notes != null) ...[gap16, AppCard(child: Text(r.notes!))],
                    if (r.hasFile) ...[gap16, ViewOriginalButton(reportId: r.id)],
                  ],
                ),
            },
          AsyncValue(:final error?) => ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(failureMessage(t, error)),
                gap16,
                OutlinedButton(onPressed: () => ref.invalidate(reportProvider(widget.reportId)), child: Text(t.retry)),
              ],
            ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

String reportFailureMessage(AppLocalizations t, String? code) => switch (code) {
      'NOT_A_REPORT' => t.failNotAReport,
      'NO_MEASUREMENTS' => t.failNoMeasurements,
      _ => extractionFailureMessage(t, code),
    };

/// AI warnings are free text, except our own range/unit codes.
String warningText(AppLocalizations t, String w) {
  final i = w.indexOf(':');
  if (i < 0) return w;
  final metric = metricName(t, w.substring(i + 1));
  return switch (w.substring(0, i)) {
    'OUT_OF_RANGE' => t.warnOutOfRange(metric),
    'UNIT_UNSUPPORTED' => t.warnUnit(metric),
    _ => w,
  };
}
