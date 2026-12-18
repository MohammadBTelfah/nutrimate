import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../ai_assistant/data/assistant_repository.dart';
import '../../ai_assistant/domain/assistant.dart';
import '../../tracking/data/tracking_repository.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../domain/nutrition_plan.dart';

/// Asks the assistant for foods with similar calories and protein to one item of a planned meal.
class SwapSheet extends ConsumerStatefulWidget {
  const SwapSheet({super.key, required this.meal});
  final PlanMeal meal;

  @override
  ConsumerState<SwapSheet> createState() => _SwapSheetState();
}

class _SwapSheetState extends ConsumerState<SwapSheet> {
  PlanItem? _item;
  FoodSwapResult? _result;
  Object? _error;
  bool _busy = false;
  final _added = <String>{};

  Future<void> _ask(PlanItem item) async {
    final lang = Localizations.localeOf(context).languageCode == 'ar' ? 'ar' : 'en';
    setState(() {
      _item = item;
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await ref.read(assistantRepositoryProvider).foodSwap(food: item.name, amount: item.quantity, unit: item.unit, lang: lang);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Adds the option as an extra meal in today's log (values marked as AI estimates).
  Future<void> _add(SwapOption o) async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final date = ref.read(todayProvider);
    try {
      await ref.read(trackingRepositoryProvider).saveLog(LogDraft(
            date: date,
            status: LogStatus.eaten,
            name: t.swapLogName(o.name),
            items: [LogItem(name: o.name, amount: o.amount, unit: o.unit, nutrients: o.nutrients, basis: 'estimate')],
          ));
      invalidateDay(ref, date);
      setState(() => _added.add(o.name));
      messenger.showSnackBar(SnackBar(content: Text(t.swapAdded)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final nf = NumberFormat('#,##0.#', Localizations.localeOf(context).toLanguageTag());
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            key: const Key('swapSheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.swapTitle(widget.meal.name), style: text.titleMedium),
              const SizedBox(height: 4),
              Text(t.swapNote, style: text.bodySmall?.copyWith(color: context.faint)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, item) in widget.meal.items.indexed)
                    ChoiceChip(
                      key: Key('swapItem_$i'),
                      label: Text(item.name),
                      selected: _item == item,
                      onSelected: _busy ? null : (_) => _ask(item),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(failureMessage(t, _error!), key: const Key('swapError'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              if (_result case final r?) ...[
                if (r.originalCalories != null)
                  Text(t.swapOriginal(nf.format(r.originalCalories), nf.format(r.originalProteinG ?? 0)), style: text.bodySmall),
                if (r.options.isEmpty) Text(t.swapNone, key: const Key('swapNone')),
                for (final (i, o) in r.options.indexed)
                  Card(
                    key: Key('swapOption_$i'),
                    margin: const EdgeInsets.only(top: 10),
                    child: ListTile(
                      title: Text([o.name, if (o.amount != null) '· ${nf.format(o.amount)} ${o.unit ?? ''}'].join(' ')),
                      subtitle: Text([
                        t.swapValues(nf.format(o.nutrients.calories ?? 0), nf.format(o.nutrients.proteinG ?? 0)),
                        if (o.note != null) o.note!,
                      ].join('\n')),
                      isThreeLine: o.note != null,
                      trailing: _added.contains(o.name)
                          ? Icon(Icons.check_circle_rounded, color: context.strong)
                          : IconButton(
                              key: Key('swapAdd_$i'),
                              tooltip: t.swapAdd,
                              icon: const Icon(Icons.add_circle_outline_rounded),
                              onPressed: () => _add(o),
                            ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
