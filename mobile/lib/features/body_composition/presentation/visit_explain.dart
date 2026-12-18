import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ui.dart';
import '../../ai_assistant/data/assistant_repository.dart';
import '../domain/body_report.dart';
import 'body_widgets.dart';

/// Counted change of the main values since the previous visit (no AI).
class VisitChanges extends StatelessWidget {
  const VisitChanges({super.key, required this.current, required this.previous});
  final BodyReport current, previous;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final rows = [
      for (final k in changeKeys)
        if (current.metric(k) case final now?)
          if (previous.metric(k) case final before? when before.unit == now.unit) (k, before, now),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    final days = current.visitDate!.difference(previous.visitDate!).inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(t.changeSinceVisit(fmtVisitDate(context, previous.visitDate))),
        AppCard(
          key: const Key('visitChanges'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (k, before, now) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(child: Text(metricName(t, k), style: text.bodyMedium)),
                      Text('${fmtValue(context, before.value)} → ${fmtValue(context, now.value, now.unit)}', style: text.bodySmall),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 86,
                        child: Text(
                          fmtDelta(context, double.parse((now.value - before.value).toStringAsFixed(2)), now.unit),
                          key: Key('change_$k'),
                          textAlign: TextAlign.end,
                          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Text(t.daysBetween(days), style: text.bodySmall?.copyWith(color: context.muted)),
            ],
          ),
        ),
      ],
    );
  }
}

/// AI explanation of a visit: loaded automatically for the newest visit, on request for older ones.
class ReportExplanationCard extends ConsumerStatefulWidget {
  const ReportExplanationCard({super.key, required this.report, required this.autoLoad, this.previousId});
  final BodyReport report;
  final bool autoLoad;
  final String? previousId;

  @override
  ConsumerState<ReportExplanationCard> createState() => _ReportExplanationCardState();
}

class _ReportExplanationCardState extends ConsumerState<ReportExplanationCard> {
  ReportExplanation? _loaded;
  bool _busy = false;
  String? _error;
  bool _started = false;

  String get _lang => Localizations.localeOf(context).languageCode == 'ar' ? 'ar' : 'en';

  ReportExplanation? get _current {
    final e = _loaded ?? widget.report.explanation;
    return e != null && e.lang == _lang && e.previousId == widget.previousId ? e : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.autoLoad && !_started && _current == null) {
      _started = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final e = await ref.read(assistantRepositoryProvider).explainReport(widget.report.id, _lang);
      if (mounted) setState(() => _loaded = e);
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final e = _current;
    Widget list(String title, List<String> items, IconData icon) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              for (final s in items)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icon, size: 18, color: context.muted),
                    const SizedBox(width: 8),
                    Expanded(child: Text(s)),
                  ]),
                ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(t.explainTitle),
        AppCard(
          key: const Key('reportExplanation'),
          child: e != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(e.headline, style: text.titleMedium),
                    if (e.changes.isNotEmpty) list(t.whatChanged, e.changes, Icons.swap_vert_rounded),
                    if (e.meaning.isNotEmpty) list(t.whatItMeans, e.meaning, Icons.lightbulb_outline),
                    if (e.focus.isNotEmpty) list(t.focusTitle, e.focus, Icons.flag_outlined),
                    const SizedBox(height: 12),
                    Text(t.aiWrittenNote, style: text.bodySmall?.copyWith(color: context.muted)),
                  ],
                )
              : _busy
                  ? Row(children: [
                      const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(t.explaining)),
                    ])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(_error!, style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
                          ),
                        Text(t.explainHint, style: text.bodySmall),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          key: const Key('explainReport'),
                          onPressed: _load,
                          icon: const Icon(Icons.auto_awesome_rounded),
                          label: Text(t.explainButton),
                        ),
                      ],
                    ),
        ),
      ],
    );
  }
}
