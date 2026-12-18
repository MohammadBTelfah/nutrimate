import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../data/supabase_auth_repository.dart';

/// Reached via the password-recovery deep link (AuthStage.passwordRecovery).
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Emits userUpdated → AuthStage.signedIn → router continues.
      await ref.read(authRepositoryProvider).updatePassword(_password.text);
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(AppLocalizations.of(context), e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final v = Validators(t);
    return FormPage(
      title: t.resetTitle,
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(labelText: t.newPassword, helperText: t.passwordRules),
                validator: v.newPassword,
              ),
              gap16,
              TextFormField(
                controller: _confirm,
                obscureText: true,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(labelText: t.confirmPassword),
                validator: v.matches(() => _password.text),
              ),
              const SizedBox(height: 24),
              FormError(_error),
              SubmitButton(label: t.updatePassword, busy: _busy, onPressed: _submit),
              gap16,
              TextButton(onPressed: () => ref.read(authRepositoryProvider).signOut(), child: Text(t.cancel)),
            ],
          ),
        ),
      ],
    );
  }
}
