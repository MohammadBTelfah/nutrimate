import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../nutrition_plans/data/plan_file_picker.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/progress_photos_repository.dart';

/// Private weekly photos, next to the InBody visits: first vs latest, plus all of them.
class ProgressPhotosScreen extends ConsumerStatefulWidget {
  const ProgressPhotosScreen({super.key});

  @override
  ConsumerState<ProgressPhotosScreen> createState() => _ProgressPhotosScreenState();
}

class _ProgressPhotosScreenState extends ConsumerState<ProgressPhotosScreen> {
  bool _busy = false;

  Future<void> _add() async {
    final t = AppLocalizations.of(context);
    final source = await showModalBottomSheet<PlanFileSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('photoCamera'),
              leading: const Icon(Icons.photo_camera_rounded),
              title: Text(t.takePhoto),
              onTap: () => Navigator.pop(ctx, PlanFileSource.camera),
            ),
            ListTile(
              key: const Key('photoGallery'),
              leading: const Icon(Icons.photo_library_rounded),
              title: Text(t.chooseFromGallery),
              onTap: () => Navigator.pop(ctx, PlanFileSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await ref.read(planFilePickerProvider).pick(source);
      if (picked == null) return;
      setState(() => _busy = true);
      await ref.read(progressPhotosRepositoryProvider).upload(picked.bytes, picked.name, ref.read(todayProvider));
      ref.invalidate(progressPhotosProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(ProgressPhoto p) async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final delete = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InteractiveViewer(
                child: Image.network(p.url, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Padding(padding: EdgeInsets.all(40), child: Icon(Icons.broken_image_outlined))),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(child: Text(_date(ctx, p.date), style: Theme.of(ctx).textTheme.titleSmall)),
                  TextButton.icon(
                    key: const Key('deletePhoto'),
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(t.delete),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (delete != true || !mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.deletePhotoTitle),
        content: Text(t.deletePhotoBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.cancel)),
          FilledButton(key: const Key('confirmDeletePhoto'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.delete)),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await ref.read(progressPhotosRepositoryProvider).delete(p.id);
      ref.invalidate(progressPhotosProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(failureMessage(t, e))));
    }
  }

  static String _date(BuildContext context, String day) =>
      DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(DateTime.parse(day));

  Widget _thumb(ProgressPhoto p, {double radius = 16}) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.network(
          p.url,
          fit: BoxFit.cover,
          // Decode thumbnails near display size, not the full upload (up to 2400 px): less memory and jank on slow phones.
          cacheWidth: 720,
          errorBuilder: (ctx, _, _) => ColoredBox(color: ctx.softSurface, child: const Icon(Icons.broken_image_outlined)),
          loadingBuilder: (ctx, child, progress) => progress == null ? child : ColoredBox(color: ctx.softSurface),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final photos = ref.watch(progressPhotosProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.progressPhotosTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('addPhoto'),
        onPressed: _busy ? null : _add,
        icon: _busy
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onAccent))
            : const Icon(Icons.add_a_photo_rounded),
        label: Text(t.addPhoto),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(progressPhotosProvider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            Row(
              children: [
                Icon(Icons.lock_rounded, size: 16, color: context.muted),
                const SizedBox(width: 6),
                Expanded(child: Text(t.photosPrivate, style: text.bodySmall?.copyWith(color: context.muted))),
              ],
            ),
            const SizedBox(height: 16),
            switch (photos) {
              AsyncValue(:final value?) when value.isEmpty =>
                Padding(padding: const EdgeInsets.only(top: 40), child: Text(t.noPhotos, key: const Key('noPhotos'), textAlign: TextAlign.center)),
              AsyncValue(:final value?) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (value.length >= 2) ...[
                      Text(t.firstVsLatest, style: text.titleMedium),
                      const SizedBox(height: 10),
                      Row(
                        key: const Key('photoCompare'),
                        children: [
                          for (final (i, p) in [value.last, value.first].indexed) ...[
                            if (i == 1) const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                children: [
                                  AspectRatio(aspectRatio: 3 / 4, child: GestureDetector(onTap: () => _open(p), child: _thumb(p, radius: 20))),
                                  const SizedBox(height: 6),
                                  Text(_date(context, p.date), style: text.labelMedium),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                    Text(t.allPhotos(value.length), style: text.titleMedium),
                    const SizedBox(height: 10),
                    GridView.count(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 3 / 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        for (final p in value)
                          GestureDetector(key: Key('photo_${p.id}'), onTap: () => _open(p), child: _thumb(p)),
                      ],
                    ),
                  ],
                ),
              AsyncValue(:final error?) => Column(
                  children: [
                    Text(failureMessage(t, error), key: const Key('photosError')),
                    TextButton(onPressed: () => ref.invalidate(progressPhotosProvider), child: Text(t.retry)),
                  ],
                ),
              _ => const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator())),
            },
          ],
        ),
      ),
    );
  }
}
