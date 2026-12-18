import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// Free-text list editor (allergies, preferences…) rendered as removable chips.
class TagInputField extends StatefulWidget {
  const TagInputField({
    super.key,
    required this.label,
    required this.values,
    required this.onChanged,
    this.helper,
    this.maxItems = 30,
    this.maxLength = 60,
  });

  final String label;
  final String? helper;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final int maxItems;
  final int maxLength;

  @override
  State<TagInputField> createState() => _TagInputFieldState();
}

class _TagInputFieldState extends State<TagInputField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final v = _controller.text.trim();
    if (v.isEmpty || widget.values.length >= widget.maxItems) return;
    if (!widget.values.any((e) => e.toLowerCase() == v.toLowerCase())) {
      widget.onChanged([...widget.values, v]);
    }
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          maxLength: widget.maxLength,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _add(),
          decoration: InputDecoration(
            labelText: widget.label,
            helperText: widget.helper ?? t.addItemHint,
            counterText: '',
            suffixIcon: IconButton(tooltip: t.add, icon: const Icon(Icons.add), onPressed: _add),
          ),
        ),
        if (widget.values.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in widget.values)
                  InputChip(
                    label: Text(v),
                    deleteButtonTooltipMessage: t.removeItem(v),
                    onDeleted: () => widget.onChanged([...widget.values]..remove(v)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
