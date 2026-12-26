import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../account/privacy_link.dart';
import '../data/supabase_auth_repository.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(authRepositoryProvider).signUp(email: _email.text, password: _password.text);
      if (!mounted || !res.needsEmailConfirmation) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t.checkEmailTitle),
          content: Text(t.checkEmailBody),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t.ok))],
        ),
      );
      if (mounted) context.go('/login');
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final v = Validators(t);
    return FormPage(
      title: t.signupTitle,
      subtitle: t.tagline,
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('signupEmail'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: t.email),
                  validator: v.email,
                ),
                gap16,
                TextFormField(
                  key: const Key('signupPassword'),
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: t.password, helperText: t.passwordRules),
                  validator: v.newPassword,
                ),
                gap16,
                TextFormField(
                  key: const Key('signupConfirm'),
                  controller: _confirm,
                  obscureText: true,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(labelText: t.confirmPassword),
                  validator: v.matches(() => _password.text),
                ),
                const SizedBox(height: 24),
                FormError(_error),
                SubmitButton(key: const Key('signupSubmit'), label: t.signUp, busy: _busy, onPressed: _submit),
                TextButton(
                  key: const Key('signupPrivacy'),
                  onPressed: () => openPrivacyPolicy(context, ref),
                  child: Text(t.signupPrivacy, textAlign: TextAlign.center),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(t.haveAccount),
                    TextButton(onPressed: () => context.go('/login'), child: Text(t.signIn)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
