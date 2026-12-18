import '../../nutrition_plans/domain/nutrition_plan.dart';

/// One line of the shopping list: a food with its total amount over the plan's days.
class ShoppingItem {
  const ShoppingItem({required this.key, required this.name, this.quantity, this.unit, required this.times});

  /// Stable id for the checked state (normalized name + unit).
  final String key;
  final String name;

  /// Sum of the written amounts (null when no amount was written).
  final double? quantity;
  final String? unit;

  /// How many times the food appears in the plan.
  final int times;
}

String _norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Every food of the plan once, amounts added up per unit. A multi-day plan covers its days once;
/// meals that repeat every day count once per day.
List<ShoppingItem> shoppingList(NutritionPlan plan) {
  final days = plan.cycleDays;
  final acc = <String, ({String name, double? qty, String? unit, int times})>{};
  for (final m in plan.meals) {
    final repeat = m.day == null ? days : 1;
    for (final i in m.items) {
      final unit = i.unit?.trim().isEmpty ?? true ? null : i.unit!.trim();
      final key = '${_norm(i.name)}|${unit == null ? '' : _norm(unit)}';
      final prev = acc[key];
      final add = i.quantity == null ? null : i.quantity! * repeat;
      acc[key] = (
        name: prev?.name ?? i.name.trim(),
        qty: prev == null ? add : (prev.qty == null || add == null ? prev.qty ?? add : prev.qty! + add),
        unit: unit,
        times: (prev?.times ?? 0) + repeat,
      );
    }
  }
  final out = [
    for (final e in acc.entries) ShoppingItem(key: e.key, name: e.value.name, quantity: e.value.qty, unit: e.value.unit, times: e.value.times),
  ]..sort((a, b) => a.name.compareTo(b.name));
  return out;
}
