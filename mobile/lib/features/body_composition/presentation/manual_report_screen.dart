import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/body_report.dart';
import 'body_providers.dart';
import 'body_widgets.dart';
import 'report_form.dart';

/// Measurements typed in by hand (no file, no AI).
class ManualReportScreen extends ConsumerWidget {
  const ManualReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: Text(t.manualMeasurements)),
      body: SafeArea(
        child: ReportForm(
          report: BodyReport(id: '', status: ReportStatus.review, visitDate: DateTime(now.year, now.month, now.day), createdAt: now),
          intro: t.manualReportIntro,
          submit: (repo, draft) => repo.createManual(draft),
          onSaved: (saved) {
            showWeightUpdated(context, saved);
            invalidateReports(ref, saved.id);
            context.pushReplacement('/body/${saved.id}');
          },
        ),
      ),
    );
  }
}
