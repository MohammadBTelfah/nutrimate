import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../data/body_reports_repository.dart';
import '../domain/body_report.dart';
import 'body_widgets.dart';

String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

class _Row {
  _Row([Measurement? m])
      : key = m?.key ?? metricSpecs.first.key,
        value = TextEditingController(text: m == null ? '' : _n(m.value)),
        label = TextEditingController(text: m?.label),
        unit = TextEditingController(text: m?.key == otherMetric ? m?.unit : ''),
        low = m?.low,
        high = m?.high,
        printedKey = m?.key;
  String key;

  /// Printed normal range from the AI reading; kept only while the metric isn't changed.
  final double? low, high;
  final String? printedKey;
  final TextEditingController value, label, unit;

  void dispose() {
    for (final c in [value, label, unit]) {
      c.dispose();
    }
  }
}

/// Editable measurements for an AI draft or a manual entry. Only what is saved here is stored.
class ReportForm extends ConsumerStatefulWidget {
  const ReportForm({super.key, required this.report, required this.onSaved, required this.submit, this.intro, this.header});
  final BodyReport report;
  final ValueChanged<BodyReport> onSaved;
  final Future<BodyReport> Function(BodyReportsRepository repo, ReportDraft draft) submit;
  final String? intro;

  /// Shown above the fields (e.g. "view original" and AI warnings).
  final Widget? header;

  @override
  ConsumerState<ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends ConsumerState<ReportForm> {
  final _form = GlobalKey<FormState>();
  late DateTime? _date = widget.report.visitDate;
  late final _device = TextEditingController(text: widget.report.device);
  late final _notes = TextEditingController(text: widget.report.notes);
  late final List<_Row> _rows = [
    for (final m in widget.report.measurements) _Row(m),
    if (widget.report.measurements.isEmpty) _Row(),
  ];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _device.dispose();
    _notes.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  String? _opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context);
    final valid = _form.currentState!.validate();
    String? problem;
    if (_date == null) problem = t.errVisitDate;
    final keys = [for (final r in _rows) if (r.key != otherMetric) r.key];
    if (keys.toSet().length != keys.length) problem = t.errDuplicateMetric;
    if (_rows.isEmpty) problem = t.errNoMeasurements;
    setState(() => _error = problem);
    if (!valid || problem != null) return;

    final draft = ReportDraft(
      visitDate: _date!,
      device: _opt(_device),
      notes: _opt(_notes),
      measurements: [
        for (final r in _rows)
          Measurement(
            key: r.key,
            label: r.key == otherMetric ? r.label.text.trim() : null,
            value: parseNumber(r.value.text, signed: true)!,
            unit: r.key == otherMetric ? r.unit.text.trim() : specOf(r.key)!.unit,
            low: r.key == r.printedKey ? r.low : null,
            high: r.key == r.printedKey ? r.high : null,
          ),
      ],
    );
    setState(() => _busy = true);
    try {
      widget.onSaved(await widget.submit(ref.read(bodyReportsRepositoryProvider), draft));
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(int i, AppLocalizations t, Validators v) {
    final r = _rows[i];
    final spec = specOf(r.key);
    return Card(
      key: Key('row$i'),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: Key('row${i}Metric'),
                    initialValue: r.key,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: t.metricLabel),
                    items: [
                      for (final s in metricSpecs) DropdownMenuItem(value: s.key, child: Text(metricName(t, s.key))),
                      DropdownMenuItem(value: otherMetric, child: Text(t.mOther)),
                    ],
                    onChanged: (k) => setState(() => r.key = k!),
                  ),
                ),
                IconButton(
                  key: Key('row${i}Remove'),
                  tooltip: t.removeMeasurement,
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _rows.removeAt(i).dispose()),
                ),
              ],
            ),
            if (r.key == otherMetric)
              TextFormField(
                key: Key('row${i}Label'),
                controller: r.label,
                maxLength: 60,
                decoration: InputDecoration(labelText: t.metricNameLabel),
                validator: v.required,
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: Key('row${i}Value'),
                    controller: r.value,
                    keyboardType: TextInputType.numberWithOptions(decimal: true, signed: (spec?.min ?? 0) < 0),
                    decoration: InputDecoration(
                      labelText: t.valueLabel,
                      suffixText: spec == null ? null : unitText(t, spec.unit),
                    ),
                    validator: spec == null ? v.numberIn(0, 100000) : v.numberIn(spec.min, spec.max),
                  ),
                ),
                if (r.key == otherMetric) ...[
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 96,
                    child: TextFormField(
                      key: Key('row${i}Unit'),
                      controller: r.unit,
                      maxLength: 20,
                      decoration: InputDecoration(labelText: t.unit),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final v = Validators(t);
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
        children: [
          if (widget.intro != null) ...[Text(widget.intro!), gap16],
          ?widget.header,
          ListTile(
            key: const Key('visitDate'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(t.visitDateLabel),
            subtitle: Text(fmtVisitDate(context, _date)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: _pickDate,
          ),
          TextFormField(
            key: const Key('device'),
            controller: _device,
            maxLength: 80,
            decoration: InputDecoration(labelText: t.deviceLabel),
          ),
          for (var i = 0; i < _rows.length; i++) _row(i, t, v),
          TextButton.icon(
            key: const Key('addMeasurement'),
            onPressed: () => setState(() => _rows.add(_Row(Measurement(
                  key: metricSpecs.firstWhere((s) => !_rows.any((r) => r.key == s.key), orElse: () => metricSpecs.first).key,
                  value: 0,
                  unit: '',
                ))
              ..value.clear())),
            icon: const Icon(Icons.add),
            label: Text(t.addMeasurement),
          ),
          TextFormField(
            key: const Key('reportNotes'),
            controller: _notes,
            maxLength: 2000,
            maxLines: 3,
            decoration: InputDecoration(labelText: t.notes),
          ),
          FormError(_error),
          gap16,
          SubmitButton(key: const Key('saveReport'), label: t.saveReport, busy: _busy, onPressed: _save),
        ],
      ),
    );
  }
}
