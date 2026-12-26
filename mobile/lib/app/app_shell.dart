import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/locale/locale_controller.dart';
import '../core/theme/app_colors.dart';
import '../features/tracking/presentation/tracking_providers.dart';
import '../core/network/offline.dart';
import '../core/theme/theme_mode_controller.dart';
import '../features/account/privacy_link.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/reminders/data/notifier.dart';
import '../features/profile/presentation/profile_controller.dart';
import '../l10n/app_localizations.dart';

typedef _Dest = ({String path, IconData icon, IconData selected, String Function(AppLocalizations) label});

final List<_Dest> _tabs = [
  (path: '/home', icon: Icons.home_outlined, selected: Icons.home_rounded, label: (t) => t.navHome),
  (path: '/schedule', icon: Icons.restaurant_menu_outlined, selected: Icons.restaurant_menu_rounded, label: (t) => t.navMeals),
  (path: '/water', icon: Icons.water_drop_outlined, selected: Icons.water_drop_rounded, label: (t) => t.waterTitle),
  (path: '/progress', icon: Icons.show_chart_outlined, selected: Icons.show_chart_rounded, label: (t) => t.navProgress),
];

/// Lets screens inside the shell open the side drawer.
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.openDrawer, required super.child});
  final VoidCallback openDrawer;

  static ShellScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope old) => false;
}

/// Main tabs: bottom navigation for the four daily sections, side drawer for everything.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  StreamSubscription<String>? _taps;
  late final OfflineStore _offline = ref.read(offlineStoreProvider);

  /// Tabs replace the current screen; other screens open on top so Back works.
  void _open(String route) {
    if (!mounted) return;
    if (_tabs.any((d) => d.path == route)) {
      context.go(route);
    } else {
      context.push(route);
    }
  }

  @override
  void initState() {
    super.initState();
    final notifier = ref.read(notifierProvider);
    // A tapped reminder opens its screen (only whitelisted routes reach here).
    _taps = notifier.taps.listen(_open);
    _offline.synced.addListener(_reload);
    final launch = notifier.takeLaunchRoute();
    if (launch != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(launch));
    }
  }

  /// Queued offline logs were sent: reload today's numbers from the server.
  void _reload() {
    if (!mounted) return;
    ref.invalidate(dashboardProvider);
    ref.invalidate(dayLogsProvider);
    ref.invalidate(waterDayProvider);
    ref.invalidate(adherenceProvider);
  }

  @override
  void dispose() {
    _offline.synced.removeListener(_reload);
    _taps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final index = _tabs.indexWhere((d) => widget.location.startsWith(d.path));
    return ShellScope(
      openDrawer: () => _scaffold.currentState?.openDrawer(),
      child: Scaffold(
        key: _scaffold,
        drawer: AppDrawer(location: widget.location),
        body: Column(
          children: [
            const OfflineBanner(),
            Expanded(child: widget.child),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index < 0 ? 0 : index,
          onDestinationSelected: (i) => context.go(_tabs[i].path),
          destinations: [
            for (final d in _tabs)
              NavigationDestination(
                key: Key('tab${d.path.replaceAll('/', '_')}'),
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selected),
                label: d.label(t),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shown while there is no connection or offline logs are waiting to be sent.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(offlineStoreProvider);
    final t = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store.offline, store.pending]),
      builder: (context, _) {
        final offline = store.offline.value, pending = store.pending.value;
        if (!offline && pending == 0) return const SizedBox.shrink();
        return Material(
          key: const Key('offlineBanner'),
          color: context.softAccent,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(offline ? Icons.cloud_off_rounded : Icons.cloud_sync_rounded, size: 18, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [offline ? t.offlineShowingSaved : t.syncing, if (pending > 0) t.offlinePending(pending)].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Leading app-bar button: back when the screen was pushed, menu otherwise.
class ShellLeading extends StatelessWidget {
  const ShellLeading({super.key});

  @override
  Widget build(BuildContext context) {
    if (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) return const BackButton();
    final shell = ShellScope.maybeOf(context);
    if (shell == null) return const SizedBox.shrink();
    return IconButton(
      key: const Key('openMenu'),
      tooltip: AppLocalizations.of(context).menu,
      icon: const Icon(Icons.menu_rounded),
      onPressed: shell.openDrawer,
    );
  }
}

class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key, required this.location});
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final name = ref.watch(profileControllerProvider).value?.profile.fullName ?? '';
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();

    void go(String path, {bool push = false}) {
      Navigator.of(context).pop();
      push ? context.push(path) : context.go(path);
    }

    Widget item(String key, IconData icon, String label, String path, {bool push = false}) {
      final selected = !push && location.startsWith(path);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: ListTile(
          key: Key(key),
          selected: selected,
          leading: Icon(icon),
          title: Text(label),
          onTap: () => go(path, push: push),
        ),
      );
    }

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  colors: [AppColors.green700, AppColors.secondary],
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.accent,
                    child: Text(initial, style: text.titleLarge?.copyWith(color: AppColors.onAccent, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 12),
                  Text(name, style: text.titleMedium?.copyWith(color: AppColors.cream50, fontWeight: FontWeight.w700)),
                  Text(t.appTitle, style: text.bodySmall?.copyWith(color: AppColors.cream200)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  item('nav_home', Icons.home_rounded, t.navHome, '/home'),
                  item('nav_schedule', Icons.restaurant_menu_rounded, t.todaySchedule, '/schedule'),
                  item('nav_water', Icons.water_drop_rounded, t.waterTitle, '/water'),
                  item('nav_progress', Icons.show_chart_rounded, t.openProgress, '/progress'),
                  const Divider(indent: 24, endIndent: 24),
                  item('nav_plans', Icons.description_rounded, t.myPlans, '/plans', push: true),
                  item('nav_body', Icons.monitor_weight_rounded, t.openBody, '/body', push: true),
                  item('nav_photos', Icons.photo_library_rounded, t.progressPhotosTitle, '/photos', push: true),
                  item('nav_fasting', Icons.timer_rounded, t.fastingTitle, '/fasting', push: true),
                  item('nav_shopping', Icons.shopping_basket_rounded, t.shoppingTitle, '/shopping', push: true),
                  item('nav_assistant', Icons.forum_rounded, t.assistantTitle, '/assistant', push: true),
                  item('nav_weekly', Icons.insights_rounded, t.weeklyTitle, '/weekly', push: true),
                  item('nav_report', Icons.picture_as_pdf_rounded, t.reportTitle, '/report', push: true),
                  item('nav_reminders', Icons.notifications_rounded, t.remindersTitle, '/reminders', push: true),
                  item('nav_profile', Icons.person_rounded, t.editProfile, '/profile/edit', push: true),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    child: ListTile(
                      key: const Key('nav_privacy'),
                      leading: const Icon(Icons.privacy_tip_rounded),
                      title: Text(t.privacyPolicy),
                      onTap: () => openPrivacyPolicy(context, ref),
                    ),
                  ),
                  item('nav_delete_account', Icons.person_remove_rounded, t.deleteAccount, '/account/delete', push: true),
                ],
              ),
            ),
            const Divider(indent: 24, endIndent: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                key: const Key('nav_language'),
                leading: const Icon(Icons.translate_rounded),
                title: Text(t.switchLanguage),
                onTap: () => ref.read(localeControllerProvider.notifier).toggle(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                key: const Key('nav_theme'),
                leading: Icon(switch (ref.watch(themeModeProvider)) {
                  ThemeMode.dark => Icons.dark_mode_rounded,
                  ThemeMode.light => Icons.light_mode_rounded,
                  ThemeMode.system => Icons.brightness_auto_rounded,
                }),
                title: Text(t.themeTitle),
                subtitle: Text(switch (ref.watch(themeModeProvider)) {
                  ThemeMode.dark => t.themeDark,
                  ThemeMode.light => t.themeLight,
                  ThemeMode.system => t.themeSystem,
                }),
                // Cycles: follow the phone → light → dark.
                onTap: () => ref.read(themeModeProvider.notifier).set(switch (ref.read(themeModeProvider)) {
                  ThemeMode.system => ThemeMode.light,
                  ThemeMode.light => ThemeMode.dark,
                  ThemeMode.dark => ThemeMode.system,
                }),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: ListTile(
                key: const Key('signOut'),
                leading: const Icon(Icons.logout_rounded, color: AppColors.error),
                title: Text(t.signOut, style: const TextStyle(color: AppColors.error)),
                onTap: () async {
                  Navigator.of(context).pop();
                  // Reminders belong to this account; clear them before signing out.
                  try {
                    await ref.read(notifierProvider).cancelAll();
                  } catch (_) {}
                  // Offline copies and queued logs belong to this account too.
                  await ref.read(offlineStoreProvider).clear();
                  await ref.read(authRepositoryProvider).signOut();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
