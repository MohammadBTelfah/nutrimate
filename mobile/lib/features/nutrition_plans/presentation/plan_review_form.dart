import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/plans_repository.dart';
import '../domain/nutrition_plan.dart';
import 'plan_widgets.dart';

String _n(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

class _ItemEdit {
  _ItemEdit([PlanItem? i])
      : name = TextEditingController(text: i?.name),
        qty = TextEditingController(text: _n(i?.quantity)),
        unit = TextEditingController(text: i?.unit),
        notes = TextEditingController(text: i?.notes);
  final TextEditingController name, qty, unit, notes;

  void dispose() {
    for (final c in [name, qty, unit, notes]) {
      c.dispose();
    }
  }
}

class _MealEdit {
  _MealEdit([PlanMeal? m])
      : name = TextEditingController(text: m?.name),
        instructions = TextEditingController(text: m?.instructions),
        kcal = TextEditingController(text: _n(m?.calories)),
        protein = TextEditingController(text: _n(m?.proteinG)),
        carbs = TextEditingController(text: _n(m?.carbsG)),
        fat = TextEditingController(text: _n(m?.fatG)),
        time = m?.time,
        day = m?.day,
        items = [for (final i in m?.items ?? const <PlanItem>[]) _ItemEdit(i)];
  final TextEditingController name, instructions, kcal, protein, carbs, fat;
  String? time;

  /// Day of a weekly plan (1–7), or null for every day.
  int? day;
  final List<_ItemEdit> items;

  void dispose() {
    for (final c in [name, instructions, kcal, protein, carbs, fat]) {
      c.dispose();
    }
    for (final i in items) {
      i.dispose();
    }
  }
}

String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

/// Editable view of the AI draft. Only what the user confirms here is saved.
class PlanReviewForm extends ConsumerStatefulWidget {
  const PlanReviewForm({super.key, required this.plan, required this.onConfirmed, this.submit, this.intro});
  final NutritionPlan plan;
  final ValueChanged<NutritionPlan> onConfirmed;

  /// Saves the draft. Defaults to confirming [plan] (the AI draft).
  final Future<NutritionPlan> Function(PlansRepository repo, PlanDraft draft, bool activate)? submit;

  /// Text above the form. Defaults to the AI review notice.
  final String? intro;

  @override
  ConsumerState<PlanReviewForm> createState() => _PlanReviewFormState();
}

class _PlanReviewFormState extends ConsumerState<PlanReviewForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.plan.title);
  late final List<_MealEdit> _meals = [for (final m in widget.plan.meals) _MealEdit(m)];
  bool _activate = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    for (final m in _meals) {
      m.dispose();
    }
    super.dispose();
  }

  PlanDraft _draft() => PlanDraft(
        title: _title.text.trim(),
        dailyTotals: widget.plan.dailyTotals,
        notes: widget.plan.notes,
        startDay: localDay(ref.read(clockProvider)()),
        meals: [
          for (final m in _meals)
            PlanMeal(
              name: m.name.text.trim(),
              day: m.day,
              time: m.time,
              instructions: _text(m.instructions),
              calories: parseNumber(m.kcal.text),
              proteinG: parseNumber(m.protein.text),
              carbsG: parseNumber(m.carbs.text),
              fatG: parseNumber(m.fat.text),
              items: [
                for (final i in m.items)
                  PlanItem(
                    name: i.name.text.trim(),
                    quantity: parseNumber(i.qty.text),
                    unit: _text(i.unit),
                    notes: _text(i.notes),
                  ),
              ],
            ),
        ],
      );

  Future<void> _confirm() async {
    final t = AppLocalizations.of(context);
    if (!_form.currentState!.validate() || _meals.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(plansRepositoryProvider);
      final saved = widget.submit != null
          ? await widget.submit!(repo, _draft(), _activate)
          : await repo.confirm(widget.plan.id, _draft(), activate: _activate);
      widget.onConfirmed(saved);
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickTime(_MealEdit m) async {
    final picked = await showTimePicker(context: context, initialTime: parseHhmm(m.time) ?? TimeOfDay.now());
    if (picked != null) setState(() => m.time = toHhmm(picked));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final v = Validators(t);
    final text = Theme.of(context).textTheme;

    String? optNum(String? s, double max) {
      if (s == null || s.trim().isEmpty) return null;
      return v.numberIn(0, max)(s);
    }

    InputDecoration dec(String label) => InputDecoration(labelText: label, isDense: true);

    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
        children: [
          Text(widget.intro ?? t.reviewIntro, style: text.bodyMedium),
          gap16,
          PlanFlags(plan: widget.plan),
          TextFormField(
            key: const Key('planTitle'),
            controller: _title,
            decoration: InputDecoration(labelText: t.planName),
            maxLength: 120,
            validator: v.required,
          ),
          for (final (mi, m) in _meals.indexed)
            Card(
              key: Key('meal$mi'),
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: Key('meal${mi}Name'),
                            controller: m.name,
                            decoration: dec(t.mealName),
                            maxLength: 120,
                            validator: v.required,
                          ),
                        ),
                        IconButton(
                          tooltip: t.removeMeal,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() => _meals.removeAt(mi).dispose()),
                        ),
                      ],
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: Key('meal${mi}Time'),
                          onPressed: () => _pickTime(m),
                          icon: const Icon(Icons.schedule),
                          label: Text(fmtTime(context, m.time)),
                        ),
                        if (m.time != null)
                          TextButton(onPressed: () => setState(() => m.time = null), child: Text(t.clearTime)),
                        DropdownButton<int?>(
                          key: Key('meal${mi}Day'),
                          value: m.day,
                          underline: const SizedBox.shrink(),
                          items: [
                            DropdownMenuItem(value: null, child: Text(t.everyDay)),
                            for (var n = 1; n <= 7; n++) DropdownMenuItem(value: n, child: Text(t.dayN(n))),
                          ],
                          onChanged: (v) => setState(() => m.day = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final (ii, it) in m.items.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                children: [
                                  TextFormField(
                                    key: Key('meal${mi}Item${ii}Name'),
                                    controller: it.name,
                                    decoration: dec(t.foodName),
                                    validator: v.required,
                                  ),
                                  TextFormField(controller: it.notes, decoration: dec(t.notes)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                key: Key('meal${mi}Item${ii}Qty'),
                                controller: it.qty,
                                decoration: dec(t.quantity),
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                validator: (s) => optNum(s, 100000),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(flex: 2, child: TextFormField(controller: it.unit, decoration: dec(t.unit))),
                            IconButton(
                              tooltip: t.removeItem(it.name.text),
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() => m.items.removeAt(ii).dispose()),
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: Key('meal${mi}AddFood'),
                        onPressed: () => setState(() => m.items.add(_ItemEdit())),
                        icon: const Icon(Icons.add),
                        label: Text(t.addFood),
                      ),
                    ),
                    TextFormField(controller: m.instructions, decoration: dec(t.instructions), maxLines: null),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final (c, label, max) in [
                          (m.kcal, t.calories, 10000.0),
                          (m.protein, t.protein, 1000.0),
                          (m.carbs, t.carbs, 2000.0),
                          (m.fat, t.fat, 1000.0),
                        ]) ...[
                          Expanded(
                            child: TextFormField(
                              controller: c,
                              decoration: dec(label),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              validator: (s) => optNum(s, max),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          OutlinedButton.icon(
            key: const Key('addMeal'),
            onPressed: () => setState(() => _meals.add(_MealEdit())),
            icon: const Icon(Icons.add),
            label: Text(t.addMeal),
          ),
          if (widget.plan.dailyTotals != null) ...[gap16, PlanTotals(plan: widget.plan)],
          CheckboxListTile(
            key: const Key('activateAfterSave'),
            contentPadding: EdgeInsets.zero,
            value: _activate,
            onChanged: (v) => setState(() => _activate = v ?? true),
            title: Text(t.activateAfterSave),
          ),
          gap16,
          FormError(_error),
          SubmitButton(key: const Key('confirmPlan'), label: t.confirmPlan, busy: _busy, onPressed: _confirm),
        ],
      ),
    );
  }
}
