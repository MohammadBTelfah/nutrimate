import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../domain/body_report.dart';
import 'body_providers.dart';
import 'body_widgets.dart';

/// Compare any two confirmed visits.
class CompareVisitsScreen extends ConsumerStatefulWidget {
  const CompareVisitsScreen({super.key});

  @override
  ConsumerState<CompareVisitsScreen> createState() => _CompareVisitsScreenState();
}

class _CompareVisitsScreenState extends ConsumerState<CompareVisitsScreen> {
  String? _a, _b;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final reports = ref.watch(reportsListProvider);

    return Scaffold(
      appBar: AppBar(title: Text(t.compareVisits)),
      body: SafeArea(
        child: reports.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(failureMessage(t, e))),
          data: (list) {
            final visits = chronological(list);
            if (visits.length < 2) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [EmptyState(icon: Icons.compare_arrows_rounded, message: Text(t.compareNeedsTwo, key: const Key('compareEmpty')))],
              );
            }
            // Default: previous visit vs latest.
            final a = visits.firstWhere((v) => v.id == _a, orElse: () => visits[visits.length - 2]);
            final b = visits.firstWhere((v) => v.id == _b, orElse: () => visits.last);
            final (older, newer) = a.visitDate!.isAfter(b.visitDate!) ? (b, a) : (a, b);
            final changes = compareVisits(older, newer);
            final sentences = changeSentences(context, changes);

            DropdownButtonFormField<String> picker(Key key, String label, BodyReport value, ValueChanged<String?> f) =>
                DropdownButtonFormField<String>(
                  key: key,
                  initialValue: value.id,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: label),
                  items: [
                    for (final v in visits.reversed)
                      DropdownMenuItem(value: v.id, child: Text(fmtVisitDate(context, v.visitDate))),
                  ],
                  onChanged: f,
                );

            return ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
              children: [
                Row(
                  children: [
                    Expanded(child: picker(const Key('visitA'), t.visitA, a, (v) => setState(() => _a = v))),
                    const SizedBox(width: 12),
                    Expanded(child: picker(const Key('visitB'), t.visitB, b, (v) => setState(() => _b = v))),
                  ],
                ),
                gap16,
                if (older.id == newer.id)
                  Text(t.sameVisit)
                else ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Table(
                        key: const Key('compareTable'),
                        columnWidths: const {0: FlexColumnWidth(2.2)},
                        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                        children: [
                          TableRow(children: [
                            for (final h in [t.metricLabel, fmtVisitDate(context, older.visitDate), fmtVisitDate(context, newer.visitDate), t.difference])
                              _cell(context, h, bold: true),
                          ]),
                          for (final c in changes)
                            TableRow(
                              key: ValueKey('cmp_${c.id}'),
                              children: [
                                _cell(context, metricName(t, c.key, c.label)),
                                _cell(context, c.from == null ? '—' : fmtValue(context, c.from!, c.unit)),
                                _cell(context, c.to == null ? '—' : fmtValue(context, c.to!, c.unit)),
                                _cell(context, c.delta == null ? '—' : fmtDelta(context, c.delta!, c.unit), bold: true),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (sentences.isNotEmpty) ...[
                    gap16,
                    Text(t.changesSummary, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    for (final s in sentences) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $s')),
                    const SizedBox(height: 4),
                    Text(t.changesCaveat, key: const Key('caveat'), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, String text, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(text, style: bold ? const TextStyle(fontWeight: FontWeight.w600) : null),
      );
}
