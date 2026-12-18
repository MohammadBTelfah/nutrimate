import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../data/tracking_repository.dart';
import '../domain/tracking.dart';
import 'tracking_widgets.dart';

/// Search the food database (or add a custom food) and pick an amount.
Future<LogItem?> pickFood(BuildContext context) => Navigator.of(context).push<LogItem>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => const FoodPickerScreen()),
    );

class FoodPickerScreen extends ConsumerStatefulWidget {
  const FoodPickerScreen({super.key});

  @override
  ConsumerState<FoodPickerScreen> createState() => _FoodPickerScreenState();
}

class _FoodPickerScreenState extends ConsumerState<FoodPickerScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  Future<List<Food>>? _results;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _search() => setState(() {
        _results = ref.read(trackingRepositoryProvider).searchFoods(_q.text);
      });

  Future<void> _choose(Food f) async {
    final item = await showDialog<LogItem>(context: context, builder: (_) => _AmountDialog(food: f));
    if (item != null && mounted) Navigator.pop(context, item);
  }

  Future<void> _custom() async {
    final food = await showDialog<Food>(context: context, builder: (_) => const _CustomFoodDialog());
    if (food != null && mounted) await _choose(food);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    return Scaffold(
      appBar: AppBar(title: Text(t.findFood)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                key: const Key('foodSearch'),
                controller: _q,
                maxLength: 60,
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t.searchFoodHint, counterText: ''),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 350), _search);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('addCustomFood'),
                  onPressed: _custom,
                  icon: const Icon(Icons.add),
                  label: Text(t.addCustomFood),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Food>>(
                future: _results,
                builder: (context, snap) {
                  if (snap.hasError) return Center(child: Text(failureMessage(t, snap.error!)));
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final foods = snap.data!;
                  if (foods.isEmpty) return Center(child: Text(t.noFoodsFound, key: const Key('noFoods')));
                  return ListView.separated(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: foods.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final f = foods[i];
                      return ListTile(
                        key: Key('food_${f.id}'),
                        title: Text(f.name(lang)),
                        subtitle: Text(
                          '${t.perServing(fmtNum(context, f.servingAmount), unitName(t, f.servingUnit))}: '
                          '${nutrientLine(context, f.nutrients)}\n${sourceText(t, f.source)}',
                        ),
                        isThreeLine: true,
                        trailing: f.verified
                            ? Tooltip(message: t.verified, child: const Icon(Icons.verified_outlined))
                            : Tooltip(message: t.unverified, child: const Icon(Icons.info_outline)),
                        onTap: () => _choose(f),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountDialog extends StatefulWidget {
  const _AmountDialog({required this.food});
  final Food food;

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final _amount = TextEditingController(text: fmtPlain(widget.food.servingAmount));
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final f = widget.food;
    final amount = parseNumber(_amount.text);
    final preview = amount == null ? null : f.nutrients.scaled(f.servingAmount, amount);
    final lang = Localizations.localeOf(context).languageCode;
    return AlertDialog(
      title: Text(f.name(lang)),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              key: const Key('foodAmount'),
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: t.amountLabel, suffixText: unitName(t, f.servingUnit)),
              validator: Validators(t).numberIn(0.01, 5000),
              onChanged: (_) => setState(() {}),
            ),
            if (preview != null) ...[
              const SizedBox(height: 8),
              Text(nutrientLine(context, preview), key: const Key('amountPreview')),
            ],
            if (!f.verified) ...[
              const SizedBox(height: 8),
              Text(t.unverifiedNote, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(
          key: const Key('addFoodConfirm'),
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(
              context,
              LogItem(
                foodId: f.id,
                name: f.name(lang),
                amount: amount,
                unit: f.servingUnit,
                nutrients: preview!,
                basis: f.custom ? 'custom' : (f.verified ? 'verified' : 'database'),
              ),
            );
          },
          child: Text(t.add),
        ),
      ],
    );
  }
}

String fmtPlain(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Shared fields for a typed-in food or item (name + optional values).
class NutrientFields extends StatelessWidget {
  const NutrientFields({super.key, required this.kcal, required this.protein, required this.carbs, required this.fat});
  final TextEditingController kcal, protein, carbs, fat;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    String? opt(String? v, num max) =>
        (v == null || v.trim().isEmpty) ? null : Validators(t).numberIn(0, max)(v);
    Widget field(Key key, TextEditingController c, String label, num max) => TextFormField(
          key: key,
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label),
          validator: (v) => opt(v, max),
        );
    return Column(
      children: [
        field(const Key('nKcal'), kcal, t.caloriesOptional, 10000),
        Row(
          children: [
            Expanded(child: field(const Key('nProtein'), protein, t.proteinG, 1000)),
            const SizedBox(width: 8),
            Expanded(child: field(const Key('nCarbs'), carbs, t.carbsG, 2000)),
            const SizedBox(width: 8),
            Expanded(child: field(const Key('nFat'), fat, t.fatG, 1000)),
          ],
        ),
      ],
    );
  }
}

Nutrients nutrientsOf(TextEditingController k, TextEditingController p, TextEditingController c, TextEditingController f) =>
    Nutrients(calories: parseNumber(k.text), proteinG: parseNumber(p.text), carbsG: parseNumber(c.text), fatG: parseNumber(f.text));

class _CustomFoodDialog extends ConsumerStatefulWidget {
  const _CustomFoodDialog();

  @override
  ConsumerState<_CustomFoodDialog> createState() => _CustomFoodDialogState();
}

class _CustomFoodDialogState extends ConsumerState<_CustomFoodDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _serving = TextEditingController(text: '100');
  final _source = TextEditingController();
  final _k = TextEditingController(), _p = TextEditingController(), _c = TextEditingController(), _f = TextEditingController();
  String _unit = 'g';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _serving, _source, _k, _p, _c, _f]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context);
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final food = await ref.read(trackingRepositoryProvider).createFood(
            name: _name.text.trim(),
            servingAmount: parseNumber(_serving.text)!,
            servingUnit: _unit,
            nutrients: nutrientsOf(_k, _p, _c, _f),
            source: _source.text.trim().isEmpty ? null : _source.text.trim(),
          );
      if (mounted) Navigator.pop(context, food);
    } catch (e) {
      setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final v = Validators(t);
    return AlertDialog(
      title: Text(t.addCustomFood),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('customName'),
              controller: _name,
              maxLength: 120,
              decoration: InputDecoration(labelText: t.foodName),
              validator: v.required,
            ),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('customServing'),
                    controller: _serving,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: t.servingLabel),
                    validator: v.numberIn(0.01, 5000),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const Key('customUnit'),
                    initialValue: _unit,
                    items: [for (final u in servingUnits) DropdownMenuItem(value: u, child: Text(unitName(t, u)))],
                    onChanged: (u) => setState(() => _unit = u!),
                  ),
                ),
              ],
            ),
            NutrientFields(kcal: _k, protein: _p, carbs: _c, fat: _f),
            TextFormField(
              key: const Key('customSource'),
              controller: _source,
              maxLength: 200,
              decoration: InputDecoration(labelText: t.sourceOptional, hintText: t.sourceHint),
            ),
            FormError(_error),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        SubmitButton(key: const Key('saveCustomFood'), label: t.save, busy: _busy, onPressed: _save),
      ],
    );
  }
}

/// Typed-in item without a database food (values optional; unknown stays unknown).
class ManualItemDialog extends StatefulWidget {
  const ManualItemDialog({super.key, this.initial});

  /// Item to edit (e.g. a photo estimate); its amount, unit and basis are kept.
  final LogItem? initial;

  @override
  State<ManualItemDialog> createState() => _ManualItemDialogState();
}

class _ManualItemDialogState extends State<ManualItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _k = _num(widget.initial?.nutrients.calories), _p = _num(widget.initial?.nutrients.proteinG);
  late final _c = _num(widget.initial?.nutrients.carbsG), _f = _num(widget.initial?.nutrients.fatG);

  static TextEditingController _num(double? v) =>
      TextEditingController(text: v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString()));

  @override
  void dispose() {
    for (final c in [_name, _k, _p, _c, _f]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.initial == null ? t.typeItIn : t.editItem),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('manualName'),
              controller: _name,
              maxLength: 120,
              decoration: InputDecoration(labelText: t.foodName),
              validator: Validators(t).required,
            ),
            NutrientFields(kcal: _k, protein: _p, carbs: _c, fat: _f),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(
          key: const Key('manualAdd'),
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            final i = widget.initial;
            Navigator.pop(
              context,
              LogItem(name: _name.text.trim(), amount: i?.amount, unit: i?.unit, nutrients: nutrientsOf(_k, _p, _c, _f), basis: i?.basis ?? 'user'),
            );
          },
          child: Text(widget.initial == null ? t.add : t.save),
        ),
      ],
    );
  }
}
