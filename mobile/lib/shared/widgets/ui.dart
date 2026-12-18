import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Dark green gradient card used for each screen's headline numbers.
class GradientHero extends StatelessWidget {
  const GradientHero({super.key, required this.child, this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            colors: [AppColors.green700, AppColors.secondary],
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
          ),
          boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 10))],
        ),
        child: DefaultTextStyle.merge(style: const TextStyle(color: AppColors.cream50), child: child),
      );
}

/// Small rounded square with a tinted icon.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.tint = AppColors.accent, this.onDark = false, this.size = 20});
  final IconData icon;
  final Color tint;
  final bool onDark;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(size * 0.45),
        decoration: BoxDecoration(
          color: onDark ? AppColors.cream50.withValues(alpha: 0.14) : tint.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(size * 0.7),
        ),
        child: Icon(icon, size: size, color: onDark ? AppColors.accent100 : tint),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Row(
          children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
            ?trailing,
          ],
        ),
      );
}

/// Card with padding and an optional tap.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.margin});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin ?? const EdgeInsets.only(bottom: 12),
        child: Card(
          color: color,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      );
}

/// Friendly empty state: large icon, message, optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message, this.action});
  final IconData icon;
  final Widget message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: context.softAccent.withValues(alpha: 0.7), shape: BoxShape.circle),
              child: Icon(icon, size: 40, color: AppColors.accent),
            ),
            const SizedBox(height: 16),
            DefaultTextStyle.merge(
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
              child: message,
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      );
}

/// Staggered fade-and-rise entrance; off when the system asks for reduced motion.
class Entrance extends StatelessWidget {
  const Entrance({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return child
        .animate(delay: (45 * index.clamp(0, 10)).ms)
        .fadeIn(duration: 380.ms, curve: Curves.easeOutCubic)
        .slideY(begin: 0.1, end: 0, duration: 480.ms, curve: Curves.easeOutCubic);
  }
}

/// Counts up to [value] once, then shows the exact formatted value.
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.format, this.style});
  final double value;
  final String Function(num) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return Text(format(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: const Duration(milliseconds: 1000),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text(format(v), style: style),
    );
  }
}

/// Compact button style for rows of actions.
final compactButton = ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
  shape: const WidgetStatePropertyAll(StadiumBorder()),
);
