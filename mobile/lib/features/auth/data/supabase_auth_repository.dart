import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_repository.dart';

/// Deep link registered in AndroidManifest.xml and Info.plist.
/// Must also be added in Supabase → Authentication → URL Configuration.
const authRedirectUrl = 'com.nutrimate.nutrimate://login-callback';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(Supabase.instance.client.auth),
);

final authStageProvider = StreamProvider<AuthStage>(
  (ref) => ref.watch(authRepositoryProvider).stages(),
);

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth);
  final GoTrueClient _auth;

  @override
  Stream<AuthStage> stages() async* {
    yield _auth.currentSession == null ? AuthStage.signedOut : AuthStage.signedIn;
    await for (final state in _auth.onAuthStateChange) {
      yield switch (state.event) {
        AuthChangeEvent.passwordRecovery => AuthStage.passwordRecovery,
        AuthChangeEvent.signedOut => AuthStage.signedOut,
        _ => state.session == null ? AuthStage.signedOut : AuthStage.signedIn,
      };
    }
  }

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  Future<String?> accessToken() async => _auth.currentSession?.accessToken;

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(() => _auth.signInWithPassword(email: email.trim(), password: password));

  @override
  Future<SignUpResult> signUp({required String email, required String password}) async {
    final AuthResponse res;
    try {
      res = await _guard(
        () => _auth.signUp(email: email.trim(), password: password, emailRedirectTo: authRedirectUrl),
      );
    } on AuthFailure catch (e) {
      // Don't reveal that an email is registered: answer exactly like a new sign-up.
      if (e.kind == AuthFailureKind.emailTaken) return const SignUpResult(needsEmailConfirmation: true);
      rethrow;
    }
    // Supabase returns a user with no identities when the email already exists
    // (anti-enumeration); treat it as "check your email" rather than leaking it.
    return SignUpResult(needsEmailConfirmation: res.session == null);
  }

  @override
  Future<void> confirmPassword(String password) =>
      _guard(() => _auth.signInWithPassword(email: _auth.currentUser?.email, password: password));

  @override
  Future<void> signOut() => _guard(() => _auth.signOut());

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.resetPasswordForEmail(email.trim(), redirectTo: authRedirectUrl));

  @override
  Future<void> updatePassword(String newPassword) =>
      _guard(() => _auth.updateUser(UserAttributes(password: newPassword)));

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AuthRetryableFetchException {
      throw const AuthFailure(AuthFailureKind.network);
    } on AuthWeakPasswordException {
      throw const AuthFailure(AuthFailureKind.weakPassword);
    } on AuthException catch (e) {
      throw AuthFailure(_map(e.code, e.statusCode));
    } on TimeoutException {
      throw const AuthFailure(AuthFailureKind.network);
    } catch (_) {
      throw const AuthFailure(AuthFailureKind.unknown);
    }
  }

  static AuthFailureKind _map(String? code, String? status) => switch (code) {
        'invalid_credentials' => AuthFailureKind.invalidCredentials,
        'email_not_confirmed' => AuthFailureKind.emailNotConfirmed,
        'user_already_exists' || 'email_exists' => AuthFailureKind.emailTaken,
        'weak_password' => AuthFailureKind.weakPassword,
        'over_request_rate_limit' || 'over_email_send_rate_limit' => AuthFailureKind.rateLimited,
        _ => status == '429' ? AuthFailureKind.rateLimited : AuthFailureKind.unknown,
      };
}
