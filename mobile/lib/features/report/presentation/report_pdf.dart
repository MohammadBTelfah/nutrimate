import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../l10n/app_localizations.dart';
import '../../body_composition/domain/body_report.dart';
import '../../body_composition/presentation/body_widgets.dart' show metricName;
import '../../fasting/domain/fast.dart';
import '../../nutrition_plans/domain/nutrition_plan.dart';
import '../../profile/domain/health_profile.dart';

/// One day of the report: what was recorded, as the dashboard reports it.
typedef ReportDay = ({String date, double kcal, int eatenPlanned, int plannedMeals, int waterMl, int? waterGoalMl});

class ReportData {
  const ReportData({
    required this.generatedAt,
    required this.profile,
    required this.plan,
    required this.latest,
    required this.previous,
    required this.days,
    required this.fasts,
  });
  final DateTime generatedAt;
  final HealthProfile profile;
  final NutritionPlan? plan;
  final BodyReport? latest, previous;
  final List<ReportDay> days;
  final List<Fast> fasts;
}

typedef ReportFonts = ({pw.Font base, pw.Font bold, List<pw.Font> fallback});

const _green = PdfColor.fromInt(0xFF14402F);
const _cream = PdfColor.fromInt(0xFFF0E9DA);
const _accent = PdfColor.fromInt(0xFFC2643F);

/// A one-to-two page summary for the user's dietitian. Values are as recorded in the app.
Future<Uint8List> buildReportPdf(ReportData d, AppLocalizations t, ReportFonts fonts) async {
  final rtl = t.localeName.startsWith('ar');
  final nf = NumberFormat('#,##0.#', t.localeName);
  String n(num? v) => v == null ? '-' : nf.format(v);
  String delta(num v) => '${v > 0 ? '+' : v < 0 ? '-' : ''}${nf.format(v.abs())}';
  String change(Measurement? before, Measurement now) => before == null || before.unit != now.unit
      ? '-'
      : delta(double.parse((now.value - before.value).toStringAsFixed(2)));
  final dayFmt = DateFormat.MMMEd(t.localeName);
  final dateFmt = DateFormat.yMMMd(t.localeName);

  pw.Widget title(String s) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(s, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _green)),
      );
  pw.Widget table(List<String> header, List<List<String>> rows) => pw.TableHelper.fromTextArray(
        headers: header,
        data: rows,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9.5),
        headerDecoration: const pw.BoxDecoration(color: _green),
        cellStyle: const pw.TextStyle(fontSize: 9.5),
        oddRowDecoration: const pw.BoxDecoration(color: _cream),
        cellAlignment: pw.Alignment.center,
        border: null,
      );

  final p = d.profile;
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: fonts.base, bold: fonts.bold, fontFallback: fonts.fallback),
  );
  final weekFasts = d.fasts.where((f) => d.generatedAt.difference(f.startedAt).inDays < 7).toList();

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      margin: const pw.EdgeInsets.all(32),
      header: (_) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _accent, width: 2))),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(t.reportPdfTitle, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _green)),
            pw.Text(dateFmt.format(d.generatedAt), style: const pw.TextStyle(fontSize: 10)),
          ],
        ),
      ),
      footer: (ctx) => pw.Text('${t.reportPdfFooter} · ${ctx.pageNumber}/${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      build: (_) => [
        title(t.reportPdfPerson),
        table(
          [t.reportPdfName, t.reportPdfHeight, t.reportPdfWeight, t.reportPdfTarget],
          [[p.fullName, '${n(p.heightCm)} cm', '${n(p.weightKg)} kg', '${n(p.targetWeightKg)} kg']],
        ),
        if (d.plan case final plan?) ...[
          title(t.reportPdfPlan),
          pw.Text(
            [
              plan.title ?? t.reportPdfPlan,
              if (plan.cycleDays > 1) t.planDays(plan.cycleDays),
              if (plan.cycleStart != null) t.reportPdfSince(dateFmt.format(DateTime.parse(plan.cycleStart!))),
            ].join(' · '),
          ),
        ],
        if (d.days.isNotEmpty) ...[
          title(t.reportPdfWeek),
          table(
            [t.reportPdfDay, t.reportPdfKcal, t.reportPdfMeals, t.reportPdfWater],
            [
              for (final day in d.days)
                [
                  dayFmt.format(DateTime.parse(day.date)),
                  n(day.kcal.round()),
                  day.plannedMeals == 0 ? '-' : '${day.eatenPlanned} / ${day.plannedMeals}',
                  day.waterGoalMl == null ? '${n(day.waterMl)} ml' : '${n(day.waterMl)} / ${n(day.waterGoalMl)} ml',
                ],
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(t.reportPdfWeekNote, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
        ],
        if (d.latest case final latest?) ...[
          title(t.reportPdfBody(dateFmt.format(latest.visitDate!))),
          table(
            [
              '',
              if (d.previous case final prev?) dateFmt.format(prev.visitDate!),
              dateFmt.format(latest.visitDate!),
              if (d.previous != null) t.reportPdfChange,
            ],
            [
              for (final k in changeKeys)
                if (latest.metric(k) case final now?)
                  [
                    metricName(t, k),
                    if (d.previous != null) n(d.previous!.metric(k)?.value),
                    '${n(now.value)} ${now.unit}'.trim(),
                    if (d.previous != null) change(d.previous!.metric(k), now),
                  ],
            ],
          ),
        ],
        if (weekFasts.isNotEmpty) ...[
          title(t.reportPdfFasting),
          pw.Text(t.reportPdfFastingLine(weekFasts.length, weekFasts.where((f) => f.reached(d.generatedAt)).length)),
        ],
        if (p.allergies.isNotEmpty || p.medicalConditions.isNotEmpty) ...[
          title(t.reportPdfNotes),
          if (p.allergies.isNotEmpty) pw.Text('${t.reportPdfAllergies}: ${p.allergies.join('، ')}'),
          if (p.medicalConditions.isNotEmpty) pw.Text('${t.reportPdfConditions}: ${p.medicalConditions.join('، ')}'),
        ],
      ],
    ),
  );
  return doc.save();
}
