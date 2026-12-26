/// Where the user is in the auth lifecycle. Drives routing.
enum AuthStage { unknown, signedOut, signedIn, passwordRecovery }

enum AuthFailureKind {
  invalidCredentials,
  emailNotConfirmed,
  emailTaken,
  weakPassword,
  rateLimited,
  network,
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.kind);
  final AuthFailureKind kind;
  @override
  String toString() => 'AuthFailure($kind)';
}

class SignUpResult {
  const SignUpResult({required this.needsEmailConfirmation});
  final bool needsEmailConfirmation;
}

/// Auth contract. Implementations must throw [AuthFailure] only.
abstract interface class AuthRepository {
  /// Emits the current stage first, then every change.
  Stream<AuthStage> stages();
  String? get currentUserId;
  String? get currentEmail;
  Future<String?> accessToken();
  Future<void> signIn({required String email, required String password});
  Future<SignUpResult> signUp({required String email, required String password});
  /// Checks the current user's password; throws [AuthFailure] when it is wrong.
  Future<void> confirmPassword(String password);
  Future<void> signOut();
  Future<void> sendPasswordReset(String email);
  Future<void> updatePassword(String newPassword);
}
