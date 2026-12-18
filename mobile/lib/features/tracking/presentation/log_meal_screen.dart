import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/ui.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../data/tracking_repository.dart';
import '../domain/tracking.dart';
import '../../ai_assistant/data/assistant_repository.dart';
import '../../ai_assistant/presentation/photo_review_sheet.dart';
import '../../nutrition_plans/data/plan_file_picker.dart';
import 'food_picker.dart';
import 'tracking_providers.dart';
import 'tracking_widgets.dart';

/// Record what was actually eaten (for a planned meal or an extra one).
class LogMealScreen extends ConsumerStatefulWidget {
  const LogMealScreen({super.key, this.planMealId, this.name, this.time});
  final String? planMealId, name, time;

  @override
  ConsumerState<LogMealScreen> createState() => _LogMealScreenState();
}

class _LogMealScreenState extends ConsumerState<LogMealScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  final _notes = TextEditingController();
  final _savedName = TextEditingController();
  late String? _time = widget.time ?? localTime(ref.read(clockProvider)());
  final List<LogItem> _items = [];
  bool _saveAsMeal = false;
  bool _busy = false;
  bool _analyzing = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _notes, _savedName]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addFromDb() async {
    final item = await pickFood(context);
    if (item != null) setState(() => _items.add(item));
  }

  Future<void> _addManual() async {
    final item = await showDialog<LogItem>(context: context, builder: (_) => const ManualItemDialog());
    if (item != null) setState(() => _items.add(item));
  }

  /// Photo → AI estimate → user picks items → added as editable "estimate" items.
  Future<void> _addFromPhoto() async {
    final t = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode == 'ar' ? 'ar' : 'en';
    final source = await showModalBottomSheet<PlanFileSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('photoCamera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(t.takePhoto),
              onTap: () => Navigator.pop(ctx, PlanFileSource.camera),
            ),
            ListTile(
              key: const Key('photoGallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(t.chooseFromGallery),
              onTap: () => Navigator.pop(ctx, PlanFileSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final file = await ref.read(planFilePickerProvider).pick(source);
    if (file == null || !mounted) return;
    setState(() {
      _analyzing = true;
      _error = null;
    });
    try {
      final estimate = await ref.read(assistantRepositoryProvider).mealPhoto(file.bytes, file.name, lang);
      if (!mounted) return;
      setState(() => _analyzing = false);
      final picked = await showModalBottomSheet<List<LogItem>>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => PhotoReviewSheet(estimate: estimate),
      );
      if (picked != null && mounted) setState(() => _items.addAll(picked));
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<void> _editItem(int i) async {
    final item = await showDialog<LogItem>(context: context, builder: (_) => ManualItemDialog(initial: _items[i]));
    if (item != null) setState(() => _items[i] = item);
  }

  Future<void> _addSaved() async {
    final t = AppLocalizations.of(context);
    final meal = await showModalBottomSheet<SavedMeal>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) => ref.watch(savedMealsProvider).when(
              loading: () => const SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
              error: (e, _) => Padding(padding: const EdgeInsets.all(24), child: Text(failureMessage(t, e))),
              data: (meals) => meals.isEmpty
                  ? Padding(padding: const EdgeInsets.all(24), child: Text(t.noSavedMeals, key: const Key('noSavedMeals')))
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final m in meals)
                          ListTile(
                            key: Key('saved_${m.id}'),
                            title: Text(m.name),
                            subtitle: Text(totalsLine(ctx, Totals.sum(m.items.map((i) => i.nutrients)))),
                            onTap: () => Navigator.pop(ctx, m),
                          ),
                      ],
                    ),
            ),
      ),
    );
    if (meal != null) setState(() => _items.addAll(meal.items));
  }

  Future<void> _save() async {
    final t = AppLocalizations.of(context);
    if (!_form.currentState!.validate()) return;
    if (_items.isEmpty) {
      setState(() => _error = t.errNoItems);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(trackingRepositoryProvider);
    final date = ref.read(todayProvider);
    try {
      await repo.saveLog(LogDraft(
        date: date,
        status: LogStatus.eaten,
        planMealId: widget.planMealId,
        name: _name.text.trim(),
        time: _time,
        items: _items,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      ));
      if (_saveAsMeal) await repo.createSavedMeal(_savedName.text.trim(), _items);
      invalidateDay(ref, date);
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final v = Validators(t);
    final totals = Totals.sum(_items.map((i) => i.nutrients));
    return Scaffold(
      appBar: AppBar(title: Text(t.logMeal)),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
            children: [
              TextFormField(
                key: const Key('logName'),
                controller: _name,
                maxLength: 120,
                decoration: InputDecoration(labelText: t.mealName),
                validator: v.required,
              ),
              ListTile(
                key: const Key('logTime'),
                contentPadding: EdgeInsets.zero,
                leading: const IconBadge(Icons.schedule_rounded),
                title: Text(t.timeLabel),
                subtitle: Text(fmtTime(context, _time)),
                onTap: () async {
                  final p = await showTimePicker(context: context, initialTime: parseHhmm(_time) ?? TimeOfDay.now());
                  if (p != null) setState(() => _time = toHhmm(p));
                },
              ),
              SectionTitle(t.whatYouAte),
              for (var i = 0; i < _items.length; i++)
                Card(
                  key: Key('item$i'),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    onTap: _items[i].foodId == null ? () => _editItem(i) : null,
                    leading: const IconBadge(Icons.restaurant_rounded, size: 18),
                    title: Text([
                      _items[i].name,
                      if (_items[i].amount != null) '${fmtNum(context, _items[i].amount)} ${unitName(t, _items[i].unit)}',
                    ].join(' · ')),
                    subtitle: Text('${nutrientLine(context, _items[i].nutrients)}\n${basisLabel(t, _items[i].basis)}'),
                    isThreeLine: true,
                    trailing: IconButton(
                      key: Key('removeItem$i'),
                      tooltip: t.removeItem(_items[i].name),
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _items.removeAt(i)),
                    ),
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const Key('addFromDb'),
                    style: compactButton,
                    onPressed: _addFromDb,
                    icon: const Icon(Icons.search),
                    label: Text(t.findFood),
                  ),
                  OutlinedButton.icon(
                    key: const Key('addFromPhoto'),
                    style: compactButton,
                    onPressed: _analyzing ? null : _addFromPhoto,
                    icon: _analyzing
                        ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.photo_camera_outlined),
                    label: Text(_analyzing ? t.analyzingPhoto : t.fromPhoto),
                  ),
                  OutlinedButton.icon(
                    key: const Key('addManualItem'),
                    style: compactButton,
                    onPressed: _addManual,
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(t.typeItIn),
                  ),
                  OutlinedButton.icon(
                    key: const Key('addSavedMeal'),
                    style: compactButton,
                    onPressed: _addSaved,
                    icon: const Icon(Icons.bookmark_outline),
                    label: Text(t.mySavedMeals),
                  ),
                ],
              ),
              if (_items.isNotEmpty) ...[
                gap16,
                GradientHero(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const IconBadge(Icons.local_fire_department_rounded, onDark: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.mealTotal, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppColors.cream200)),
                            const SizedBox(height: 4),
                            Text(
                              totalsLine(context, totals),
                              key: const Key('logTotals'),
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: AppColors.cream50),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IncompleteNote(count: totals.incompleteItems),
              ],
              gap16,
              TextFormField(
                key: const Key('logNotes'),
                controller: _notes,
                maxLength: 1000,
                maxLines: 2,
                decoration: InputDecoration(labelText: t.notes),
              ),
              CheckboxListTile(
                key: const Key('saveAsMeal'),
                contentPadding: EdgeInsets.zero,
                value: _saveAsMeal,
                title: Text(t.saveAsMeal),
                onChanged: (v) => setState(() {
                  _saveAsMeal = v!;
                  if (_saveAsMeal && _savedName.text.isEmpty) _savedName.text = _name.text;
                }),
              ),
              if (_saveAsMeal)
                TextFormField(
                  key: const Key('savedMealName'),
                  controller: _savedName,
                  maxLength: 120,
                  decoration: InputDecoration(labelText: t.savedMealName),
                  validator: v.required,
                ),
              FormError(_error),
              gap16,
              SubmitButton(key: const Key('saveLog'), label: t.save, busy: _busy, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
