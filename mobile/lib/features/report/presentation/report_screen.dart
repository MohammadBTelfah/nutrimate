import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ui.dart';
import '../../body_composition/data/body_reports_repository.dart';
import '../../body_composition/domain/body_report.dart';
import '../../fasting/data/fasting_repository.dart';
import '../../nutrition_plans/data/plans_repository.dart';
import '../../profile/presentation/profile_controller.dart';
import '../../tracking/data/tracking_repository.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import 'report_pdf.dart';

/// Fonts with Arabic glyphs, fetched by the printing package from Google Fonts (cached on the device).
final reportFontsProvider = Provider<Future<ReportFonts> Function(bool arabic)>((_) => (arabic) async {
      final latin = await PdfGoogleFonts.notoSansRegular();
      final latinBold = await PdfGoogleFonts.notoSansBold();
      final ar = await PdfGoogleFonts.notoNaskhArabicRegular();
      final arBold = await PdfGoogleFonts.notoNaskhArabicBold();
      return arabic ? (base: ar, bold: arBold, fallback: [latin]) : (base: latin, bold: latinBold, fallback: [ar]);
    });

/// Opens the system share sheet with the PDF.
final reportSharerProvider = Provider<Future<void> Function(Uint8List bytes, String filename)>(
  (_) => (bytes, filename) => Printing.sharePdf(bytes: bytes, filename: filename),
);

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _make() async {
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final now = ref.read(clockProvider)();
      final profile = ref.read(profileControllerProvider).value?.profile;
      if (profile == null) throw StateError('no profile');
      final tracking = ref.read(trackingRepositoryProvider);
      final days = <ReportDay>[];
      for (var i = 6; i >= 0; i--) {
        final day = localDay(now.subtract(Duration(days: i)));
        final d = await tracking.dashboard(day, i == 0 ? localTime(now) : '23:59');
        days.add((
          date: day,
          kcal: d.consumed.calories,
          eatenPlanned: d.eatenPlanned,
          plannedMeals: d.plannedMeals,
          waterMl: d.waterMl,
          waterGoalMl: d.waterGoalMl,
        ));
      }
      final reports = chronological(await ref.read(bodyReportsRepositoryProvider).list());
      final latest = reports.isEmpty ? null : reports.last;
      final data = ReportData(
        generatedAt: now,
        profile: profile,
        plan: await ref.read(plansRepositoryProvider).active(),
        latest: latest,
        previous: latest == null ? null : previousVisit(reports, latest),
        days: days,
        fasts: (await ref.read(fastingRepositoryProvider).state()).history,
      );
      final fonts = await ref.read(reportFontsProvider)(t.localeName.startsWith('ar'));
      final bytes = await buildReportPdf(data, t, fonts);
      await ref.read(reportSharerProvider)(bytes, 'nutrimate-report-${localDay(now)}.pdf');
    } catch (e) {
      if (mounted) setState(() => _error = e is StateError ? t.reportFailed : failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t.reportTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.reportIntro, style: text.bodyLarge),
                  const SizedBox(height: 12),
                  for (final line in [t.reportIncludesPlan, t.reportIncludesWeek, t.reportIncludesBody, t.reportIncludesFasting])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(Icons.check_rounded, size: 18, color: context.muted),
                        const SizedBox(width: 8),
                        Expanded(child: Text(line)),
                      ]),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, key: const Key('reportError'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            FilledButton.icon(
              key: const Key('makeReport'),
              onPressed: _busy ? null : _make,
              icon: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.picture_as_pdf_rounded),
              label: Text(_busy ? t.reportMaking : t.reportMake),
            ),
            const SizedBox(height: 12),
            Text(t.reportPrivacy, style: text.bodySmall?.copyWith(color: context.muted)),
          ],
        ),
      ),
    );
  }
}
