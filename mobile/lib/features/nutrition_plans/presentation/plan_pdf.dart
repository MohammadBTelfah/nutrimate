import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../l10n/app_localizations.dart';
import '../../report/presentation/report_pdf.dart' show ReportFonts;
import '../domain/nutrition_plan.dart';
import 'plan_widgets.dart' show planTitle;

const _green = PdfColor.fromInt(0xFF14402F);
const _greenSoft = PdfColor.fromInt(0xFF2F6B52);
const _cream = PdfColor.fromInt(0xFFF0E9DA);
const _creamLight = PdfColor.fromInt(0xFFF8F4EC);
const _accent = PdfColor.fromInt(0xFFC2643F);

/// The plan as a printable table in the brand style: one block per day, meals with times, foods and calories.
Future<Uint8List> buildPlanPdf(NutritionPlan plan, AppLocalizations t, ReportFonts fonts, Uint8List logo, DateTime now) async {
  final rtl = t.localeName.startsWith('ar');
  final nf = NumberFormat('#,##0.#', t.localeName);
  final logoImg = pw.MemoryImage(logo);
  final days = plan.cycleDays;

  String food(PlanItem it) {
    final qty = [if (it.quantity != null) nf.format(it.quantity), if (it.unit != null) it.unit].join(' ');
    return [if (qty.isNotEmpty) qty, it.name, if (it.notes != null) '(${it.notes})'].join(' ');
  }

  String kcalOf(PlanMeal m) {
    final c = m.shown.calories;
    return c == null ? '-' : '${m.usesEstimate ? '~' : ''}${nf.format(c.round())}';
  }

  pw.Widget cell(String s, {bool bold = false, PdfColor? color, pw.TextAlign align = pw.TextAlign.center}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: pw.Text(s, textAlign: align, style: pw.TextStyle(fontSize: 9.5, fontWeight: bold ? pw.FontWeight.bold : null, color: color)),
      );

  pw.Widget dayBlock(int day) {
    final meals = plan.mealsForDay(day);
    final total = MacroTotals.shownSumOf(meals).calories;
    final approx = meals.any((m) => m.usesEstimate);
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(10), border: pw.Border.all(color: _cream, width: 1)),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: const pw.BoxDecoration(
              color: _green,
              borderRadius: pw.BorderRadius.only(topLeft: pw.Radius.circular(10), topRight: pw.Radius.circular(10)),
            ),
            child: pw.Row(children: [
              pw.Text(days > 1 ? t.pdfDay(day) : t.pdfEveryDay,
                  style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 11.5)),
              pw.Spacer(),
              if (total != null)
                pw.Text('${t.pdfDailyTotal}: ${approx ? '~' : ''}${nf.format(total.round())} ${t.pdfKcal}',
                    style: const pw.TextStyle(color: _cream, fontSize: 9.5)),
            ]),
          ),
          pw.Table(
            columnWidths: const {0: pw.FixedColumnWidth(48), 1: pw.FixedColumnWidth(78), 2: pw.FlexColumnWidth(), 3: pw.FixedColumnWidth(52)},
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: _cream),
                children: [
                  cell(t.pdfTime, bold: true, color: _green),
                  cell(t.pdfMeal, bold: true, color: _green),
                  cell(t.pdfFoods, bold: true, color: _green),
                  cell(t.pdfKcal, bold: true, color: _green),
                ],
              ),
              for (final (i, m) in meals.indexed)
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: i.isOdd ? _creamLight : PdfColors.white),
                  verticalAlignment: pw.TableCellVerticalAlignment.middle,
                  children: [
                    cell(m.effectiveTime ?? '-', color: _accent, bold: true),
                    cell(m.name, bold: true, color: _green),
                    cell(
                      [for (final it in m.items) '• ${food(it)}', if (m.instructions != null) m.instructions!].join('\n'),
                      align: rtl ? pw.TextAlign.right : pw.TextAlign.left,
                    ),
                    cell(kcalOf(m)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  final doc = pw.Document(theme: pw.ThemeData.withFont(base: fonts.base, bold: fonts.bold, fontFallback: fonts.fallback));
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 24),
      header: (ctx) => ctx.pageNumber > 1
          ? pw.SizedBox()
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 14),
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(color: _green, borderRadius: pw.BorderRadius.circular(14)),
              child: pw.Row(children: [
                pw.ClipRRect(horizontalRadius: 10, verticalRadius: 10, child: pw.Image(logoImg, width: 46, height: 46)),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text('NutriMate', style: const pw.TextStyle(color: _cream, fontSize: 9.5, letterSpacing: 1)),
                    pw.SizedBox(height: 2),
                    pw.Text(planTitle(t, plan.title),
                        style: pw.TextStyle(color: PdfColors.white, fontSize: 17, fontWeight: pw.FontWeight.bold)),
                  ]),
                ),
                pw.Text(t.pdfGeneratedOn(DateFormat.yMMMd(t.localeName).format(now)),
                    style: const pw.TextStyle(color: _cream, fontSize: 8.5)),
              ]),
            ),
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 6),
        child: pw.Row(children: [
          pw.Container(width: 6, height: 6, decoration: const pw.BoxDecoration(color: _accent, shape: pw.BoxShape.circle)),
          pw.SizedBox(width: 6),
          pw.Text('NutriMate', style: const pw.TextStyle(color: _greenSoft, fontSize: 8)),
          pw.Spacer(),
          pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(color: _greenSoft, fontSize: 8)),
        ]),
      ),
      build: (_) => [
        if (plan.generated)
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 12),
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFFF7E6DE),
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: _accent, width: 0.8),
            ),
            child: pw.Text(t.pdfAiNote, style: const pw.TextStyle(color: _accent, fontSize: 9.5)),
          ),
        for (var d = 1; d <= days; d++) dayBlock(d),
        if (plan.notes != null)
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(color: _creamLight, borderRadius: pw.BorderRadius.circular(10)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(t.pdfNotes, style: pw.TextStyle(color: _green, fontWeight: pw.FontWeight.bold, fontSize: 11)),
              pw.SizedBox(height: 4),
              pw.Text(plan.notes!, style: const pw.TextStyle(fontSize: 9.5)),
            ]),
          ),
      ],
    ),
  );
  return doc.save();
}
