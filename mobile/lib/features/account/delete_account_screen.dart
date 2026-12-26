import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/locale/locale_controller.dart';
import '../../core/network/api_failure.dart';
import '../../core/network/offline.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/form_widgets.dart';
import '../auth/data/supabase_auth_repository.dart';
import '../reminders/data/notifier.dart';
import '../widget/home_widget_sync.dart';
import 'account_repository.dart';

/// Explains what is deleted, asks for the password, then deletes the account for good.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final t = AppLocalizations.of(context);
    if (_password.text.isEmpty) return setState(() => _error = t.deleteAccountPassword);
    setState(() {
      _busy = true;
      _error = null;
    });
    // Read first: signing out closes this screen.
    final auth = ref.read(authRepositoryProvider);
    final notifier = ref.read(notifierProvider);
    final offline = ref.read(offlineStoreProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final writeWidget = ref.read(homeWidgetWriterProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await auth.confirmPassword(_password.text);
      await ref.read(accountRepositoryProvider).delete();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = failureMessage(t, e);
        });
      }
      return;
    }
    // The account is gone; nothing below may stop the sign-out.
    for (final step in [
      notifier.cancelAll,
      offline.clear,
      () => clearAccountPrefs(prefs),
      () => writeWidget('', ''),
      auth.signOut,
    ]) {
      try {
        await step();
      } catch (_) {}
    }
    messenger.showSnackBar(SnackBar(content: Text(t.accountDeleted)));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(t.deleteAccount)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(t.deleteAccountBody),
              gap16,
              Text(t.deleteAccountForever, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 24),
              TextField(
                key: const Key('deletePassword'),
                controller: _password,
                obscureText: true,
                enabled: !_busy,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: t.password, helperText: t.deleteAccountPassword),
              ),
              const SizedBox(height: 24),
              FormError(_error),
              FilledButton(
                key: const Key('deleteAccountSubmit'),
                style: FilledButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError),
                onPressed: _busy ? null : _delete,
                child: _busy
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(t.deleteAccountConfirm),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
