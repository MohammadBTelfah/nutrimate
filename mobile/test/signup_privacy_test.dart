import 'package:flutter_test/flutter_test.dart';
import 'package:nutrimate/features/auth/data/supabase_auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TakenEmail extends GoTrueClient {
  _TakenEmail() : super(url: 'https://example.invalid/auth/v1');
  @override
  Future<AuthResponse> signUp({
    String? email,
    String? phone,
    required String password,
    String? emailRedirectTo,
    Map<String, dynamic>? data,
    String? captchaToken,
    OtpChannel channel = OtpChannel.sms,
  }) async =>
      throw const AuthException('User already registered', code: 'user_already_exists', statusCode: '422');
}

void main() {
  test('signing up with a registered email looks the same as a new sign-up', () async {
    final r = await SupabaseAuthRepository(_TakenEmail()).signUp(email: 'a@b.co', password: 'Secret123!');
    expect(r.needsEmailConfirmation, isTrue);
  });
}
