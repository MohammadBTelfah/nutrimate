import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../nutrition_plans/presentation/plan_widgets.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_widgets.dart';
import '../domain/assistant.dart';

String confidenceLabel(AppLocalizations t, String c) => switch (c) {
      'high' => t.confidenceHigh,
      'medium' => t.confidenceMedium,
      _ => t.confidenceLow,
    };

/// Lets the user pick which estimated foods to add. Nothing is saved here.
class PhotoReviewSheet extends StatefulWidget {
  const PhotoReviewSheet({super.key, required this.estimate});
  final PhotoEstimate estimate;

  @override
  State<PhotoReviewSheet> createState() => _PhotoReviewSheetState();
}

class _PhotoReviewSheetState extends State<PhotoReviewSheet> {
  late final _selected = List<bool>.filled(widget.estimate.items.length, true);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final e = widget.estimate;
    final empty = !e.isFood || e.items.isEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.photoReviewTitle, style: text.titleLarge),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: context.softSurface, borderRadius: BorderRadius.circular(12)),
              child: Text(t.photoEstimateNote, key: const Key('photoEstimateNote'), style: text.bodySmall),
            ),
            const SizedBox(height: 8),
            if (empty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(t.photoNotFood, key: const Key('photoNotFood'), textAlign: TextAlign.center),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (i, item) in e.items.indexed)
                      CheckboxListTile(
                        key: Key('photoItem$i'),
                        value: _selected[i],
                        onChanged: (v) => setState(() => _selected[i] = v ?? false),
                        contentPadding: EdgeInsets.zero,
                        title: Text([
                          item.name,
                          if (item.grams != null) t.gramsApprox(fmtNum(context, item.grams)),
                        ].join(' · ')),
                        subtitle: Text('${nutrientLine(context, item.nutrients)}\n${confidenceLabel(t, item.confidence)}'),
                        isThreeLine: true,
                      ),
                  ],
                ),
              ),
            for (final w in e.warnings)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, size: 16, color: AppColors.accent),
                    const SizedBox(width: 6),
                    Expanded(child: Text(w, style: text.bodySmall)),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            if (!empty)
              FilledButton(
                key: const Key('addSelected'),
                onPressed: _selected.contains(true)
                    ? () => Navigator.pop<List<LogItem>>(context, [
                          for (final (i, item) in e.items.indexed)
                            if (_selected[i]) item.toLogItem(),
                        ])
                    : null,
                child: Text(t.addSelected),
              ),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
          ],
        ),
      ),
    );
  }
}
