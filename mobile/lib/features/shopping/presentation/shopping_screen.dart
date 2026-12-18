import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/locale/locale_controller.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ui.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../../nutrition_plans/presentation/plans_providers.dart';
import '../domain/shopping_list.dart';

/// Shopping list for the active plan's week; ticks are kept on the device per plan.
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  Set<String>? _checked;
  String? _planId;

  String _prefsKey(String planId) => 'shopping_$planId';

  Set<String> _load(String planId) {
    if (_planId != planId || _checked == null) {
      _planId = planId;
      _checked = (ref.read(sharedPrefsProvider).getStringList(_prefsKey(planId)) ?? const []).toSet();
    }
    return _checked!;
  }

  void _save(String planId, Set<String> checked) {
    setState(() => _checked = checked);
    ref.read(sharedPrefsProvider).setStringList(_prefsKey(planId), checked.toList());
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final plan = ref.watch(activePlanProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.shoppingTitle)),
      body: SafeArea(
        child: plan.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(failureMessage(t, e))),
          data: (p) {
            if (p == null) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(t.shoppingNoPlan, key: const Key('shoppingNoPlan'))));
            final items = shoppingList(p);
            final checked = _load(p.id);
            final left = items.where((i) => !checked.contains(i.key)).length;
            return ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 32),
              children: [
                Text(p.cycleDays > 1 ? t.shoppingIntroDays(p.cycleDays) : t.shoppingIntroDay, style: text.bodyMedium),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(child: Text(t.shoppingLeft(left, items.length), key: const Key('shoppingLeft'), style: text.titleSmall)),
                    if (checked.isNotEmpty)
                      TextButton(key: const Key('shoppingReset'), onPressed: () => _save(p.id, {}), child: Text(t.shoppingReset)),
                  ],
                ),
                const SizedBox(height: 8),
                AppCard(
                  child: Column(
                    children: [
                      for (final i in items)
                        CheckboxListTile(
                          key: Key('shop_${i.key}'),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          
                          value: checked.contains(i.key),
                          onChanged: (v) => _save(p.id, {...checked}..removeWhere((k) => k == i.key)..addAll([if (v == true) i.key])),
                          title: Text(
                            i.name,
                            style: checked.contains(i.key)
                                ? text.bodyLarge?.copyWith(decoration: TextDecoration.lineThrough, color: AppColors.green300)
                                : text.bodyLarge,
                          ),
                          subtitle: switch ([
                            if (i.quantity != null) '${fmtNum(context, i.quantity)}${i.unit != null ? ' ${i.unit}' : ''}',
                            if (i.times > 1) t.shoppingTimes(i.times),
                          ]) {
                            final parts when parts.isNotEmpty => Text(parts.join(' · ')),
                            _ => null,
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(t.shoppingNote, style: text.bodySmall?.copyWith(color: context.muted)),
              ],
            );
          },
        ),
      ),
    );
  }
}
