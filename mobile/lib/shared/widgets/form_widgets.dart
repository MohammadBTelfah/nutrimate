import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/locale/locale_controller.dart';
import '../../core/theme/app_colors.dart';
import 'ui.dart';
import '../../l10n/app_localizations.dart';

/// Language toggle used in app bars.
class LanguageToggle extends ConsumerWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
        key: const Key('switchLanguage'),
        onPressed: () => ref.read(localeControllerProvider.notifier).toggle(),
        child: Text(AppLocalizations.of(context).switchLanguage),
      );
}

/// Scrollable single-column form page with a title and optional subtitle.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.title, this.subtitle, required this.children, this.showBack = false});
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: showBack, actions: const [LanguageToggle()]),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 32),
              children: [
                Entrance(
                  index: 0,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            colors: [AppColors.green700, AppColors.secondary],
                            begin: AlignmentDirectional.topStart,
                            end: AlignmentDirectional.bottomEnd,
                          ),
                        ),
                        child: const Icon(Icons.eco_rounded, color: AppColors.accent100, size: 30),
                      ),
                      const SizedBox(height: 20),
                      Text(title, style: text.headlineMedium),
                      if (subtitle != null) ...[
                        const SizedBox(height: 8),
                        Text(subtitle!, style: text.bodyMedium?.copyWith(color: context.muted)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Entrance(
                  index: 1,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Primary action that disables itself and shows progress while [busy].
class SubmitButton extends StatelessWidget {
  const SubmitButton({super.key, required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : Text(label),
      );
}

/// Inline error text announced to screen readers.
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        liveRegion: true,
        child: Text(message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ),
    );
  }
}

const gap16 = SizedBox(height: 16);
