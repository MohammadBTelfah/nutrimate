import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../l10n/app_localizations.dart';
import '../../report/presentation/report_pdf.dart' show ReportFonts;
import '../domain/nutrition_plan.dart';
import 'plan_widgets.dart' show planTitle;

const _green = PdfColor.fromInt(0xFF14402F);
const _greenMid = PdfColor.fromInt(0xFF1E5640);
const _cream = PdfColor.fromInt(0xFFF0E9DA);
const _creamLight = PdfColor.fromInt(0xFFFAF6EE);
const _line = PdfColor.fromInt(0xFFE2D8C3);
const _accent = PdfColor.fromInt(0xFFC2643F);
const _accentSoft = PdfColor.fromInt(0xFFF7E6DE);

/// Arabic ordinal day names, as dietitians write them on weekly tables.
const _arDays = ['الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع'];

/// The plan as a weekly table like a dietitian's: meals as rows, days as columns, in the brand style.
/// [t] decides the language; the app passes Arabic.
Future<Uint8List> buildPlanPdf(NutritionPlan plan, AppLocalizations t, ReportFonts fonts, Uint8List logo, DateTime now) async {
  final rtl = t.localeName.startsWith('ar');
  final nf = NumberFormat('#,##0.#', 'en');
  final days = plan.cycleDays;
  final byDay = [for (var d = 1; d <= days; d++) plan.mealsForDay(d)];
  final rows = byDay.fold(0, (m, l) => l.length > m ? l.length : m);

  String dayName(int d) => rtl && d <= 7 ? 'اليوم ${_arDays[d - 1]}' : t.pdfDay(d);
  String food(PlanItem it) {
    final qty = [if (it.quantity != null) nf.format(it.quantity), if (it.unit != null) it.unit].join(' ');
    return [if (qty.isNotEmpty) qty, it.name, if (it.notes != null) '(${it.notes})'].join(' ');
  }

  final small = days > 4 ? 7.6 : 9.0;
  final align = rtl ? pw.TextAlign.right : pw.TextAlign.left;
  pw.Widget head(String s) => pw.Container(
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: pw.Text(s, textAlign: pw.TextAlign.center, style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9.5)),
      );

  pw.Widget mealCell(PlanMeal? m) {
    if (m == null) return pw.SizedBox();
    final kcal = m.shown.calories;
    return pw.Padding(
      padding: const pw.EdgeInsets.all(5),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        for (final it in m.items)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Text('• ${food(it)}', textAlign: align, style: pw.TextStyle(fontSize: small)),
          ),
        if (m.instructions != null) pw.Text(m.instructions!, textAlign: align, style: pw.TextStyle(fontSize: small - 0.6, color: _greenMid)),
        if (kcal != null)
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 3),
            alignment: rtl ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
            child: pw.Text('${m.usesEstimate ? '~' : ''}${nf.format(kcal.round())} ${t.pdfKcal}',
                style: pw.TextStyle(fontSize: small - 0.8, color: _accent, fontWeight: pw.FontWeight.bold)),
          ),
      ]),
    );
  }

  pw.Widget mealLabel(int i) {
    final m = byDay.firstWhere((l) => l.length > i)[i];
    return pw.Container(
      color: _cream,
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      alignment: pw.Alignment.center,
      child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Text(m.name, textAlign: pw.TextAlign.center, style: pw.TextStyle(color: _green, fontWeight: pw.FontWeight.bold, fontSize: 10)),
        if (m.effectiveTime != null) pw.Text(m.effectiveTime!, style: const pw.TextStyle(color: _accent, fontSize: 8)),
      ]),
    );
  }

  final totals = [
    for (final l in byDay)
      (kcal: MacroTotals.shownSumOf(l).calories, approx: l.any((m) => m.usesEstimate)),
  ];

  final table = pw.Table(
    border: pw.TableBorder.symmetric(inside: const pw.BorderSide(color: _line, width: 0.6)),
    columnWidths: {0: const pw.FixedColumnWidth(70), for (var d = 1; d <= days; d++) d: const pw.FlexColumnWidth()},
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _green),
        children: [head(t.pdfMeal), for (var d = 1; d <= days; d++) head(days > 1 ? dayName(d) : t.pdfEveryDay)],
      ),
      for (var i = 0; i < rows; i++)
        pw.TableRow(
          decoration: pw.BoxDecoration(color: i.isOdd ? _creamLight : PdfColors.white),
          // Every cell fills the row height, so the meal column's color runs top to bottom.
          verticalAlignment: pw.TableCellVerticalAlignment.full,
          children: [mealLabel(i), for (final l in byDay) mealCell(i < l.length ? l[i] : null)],
        ),
      if (totals.any((x) => x.kcal != null))
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _accentSoft),
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.all(6),
              child: pw.Text(t.pdfDailyTotal, textAlign: pw.TextAlign.center, style: pw.TextStyle(color: _accent, fontWeight: pw.FontWeight.bold, fontSize: 9)),
            ),
            for (final x in totals)
              pw.Padding(
                padding: const pw.EdgeInsets.all(6),
                child: pw.Text(x.kcal == null ? '-' : '${x.approx ? '~' : ''}${nf.format(x.kcal!.round())}',
                    textAlign: pw.TextAlign.center, style: pw.TextStyle(color: _accent, fontWeight: pw.FontWeight.bold, fontSize: 9.5)),
              ),
          ],
        ),
    ],
  );

  final doc = pw.Document(theme: pw.ThemeData.withFont(base: fonts.base, bold: fonts.bold, fontFallback: fonts.fallback));
  doc.addPage(
    pw.MultiPage(
      pageFormat: days > 2 ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      margin: const pw.EdgeInsets.fromLTRB(22, 18, 22, 18),
      header: (ctx) => ctx.pageNumber > 1
          ? pw.SizedBox()
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: pw.BoxDecoration(color: _green, borderRadius: pw.BorderRadius.circular(12)),
              child: pw.Row(children: [
                pw.ClipRRect(horizontalRadius: 9, verticalRadius: 9, child: pw.Image(pw.MemoryImage(logo), width: 40, height: 40)),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text('NutriMate', style: const pw.TextStyle(color: _cream, fontSize: 9)),
                    pw.Text(planTitle(t, plan.title), style: pw.TextStyle(color: PdfColors.white, fontSize: 16, fontWeight: pw.FontWeight.bold)),
                  ]),
                ),
                pw.Text(t.pdfGeneratedOn(DateFormat('d/M/yyyy').format(now)), style: const pw.TextStyle(color: _cream, fontSize: 8.5)),
              ]),
            ),
      footer: (ctx) => pw.Row(children: [
        pw.Container(width: 6, height: 6, decoration: const pw.BoxDecoration(color: _accent, shape: pw.BoxShape.circle)),
        pw.SizedBox(width: 5),
        pw.Text('NutriMate', style: const pw.TextStyle(color: _greenMid, fontSize: 8)),
        pw.Spacer(),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(color: _greenMid, fontSize: 8)),
      ]),
      build: (_) => [
        if (plan.generated)
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(color: _accentSoft, borderRadius: pw.BorderRadius.circular(8), border: pw.Border.all(color: _accent, width: 0.7)),
            child: pw.Text(t.pdfAiNote, style: const pw.TextStyle(color: _accent, fontSize: 9)),
          ),
        pw.Container(
          decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(10), border: pw.Border.all(color: _green, width: 1)),
          child: pw.ClipRRect(horizontalRadius: 10, verticalRadius: 10, child: table),
        ),
        if (plan.notes != null)
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 10),
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(color: _creamLight, borderRadius: pw.BorderRadius.circular(10), border: pw.Border.all(color: _line)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(t.pdfNotes, style: pw.TextStyle(color: _green, fontWeight: pw.FontWeight.bold, fontSize: 10.5)),
              pw.SizedBox(height: 3),
              pw.Text(plan.notes!, style: const pw.TextStyle(fontSize: 9)),
            ]),
          ),
      ],
    ),
  );
  return doc.save();
}
