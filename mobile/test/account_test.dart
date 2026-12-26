import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrimate/core/network/api_failure.dart';
import 'package:nutrimate/features/account/account_repository.dart';
import 'package:nutrimate/features/account/privacy_link.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

class _FakeAccount implements AccountRepository {
  int deletions = 0;
  Object? error;
  @override
  Future<void> delete() async {
    if (error != null) throw error!;
    deletions++;
  }
}

void main() {
  late FakeAuth auth;
  late _FakeAccount account;
  setUp(() {
    auth = FakeAuth(AuthStage.signedIn);
    account = _FakeAccount();
  });

  Future<void> openDelete(WidgetTester tester) async {
    await tester.pumpWidget(await buildApp(
      auth: auth,
      profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
      prefs: {'app_locale': 'en', 'reminder_settings': '{}', 'shopping_p1': ['rice'], 'offline_cache': '{}', 'theme_mode': 'dark'},
      overrides: [accountRepositoryProvider.overrideWithValue(account)],
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openMenu')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('nav_delete_account')), 100, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).last);
    await tester.tap(find.byKey(const Key('nav_delete_account')));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String password) async {
    await tester.enterText(find.byKey(const Key('deletePassword')), password);
    await tester.tap(find.byKey(const Key('deleteAccountSubmit')));
    await tester.pumpAndSettle();
  }

  testWidgets('deletes after the password, clears the phone and returns to login', (tester) async {
    await openDelete(tester);
    await submit(tester, 'Secret123!');
    expect(auth.calls, contains('confirm:Secret123!'));
    expect(account.deletions, 1);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Your account and all its data were deleted.'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'app_locale', 'theme_mode'});
  });

  testWidgets('an empty or wrong password deletes nothing', (tester) async {
    await openDelete(tester);
    await submit(tester, '');
    expect(auth.calls, isEmpty);
    auth.signInError = const AuthFailure(AuthFailureKind.invalidCredentials);
    await submit(tester, 'wrong');
    expect(account.deletions, 0);
    expect(find.byKey(const Key('deletePassword')), findsOneWidget);
  });

  testWidgets('a server failure keeps the user signed in with a message', (tester) async {
    account.error = const ApiFailure(ApiFailureKind.server, 'ACCOUNT_DELETE_FAILED');
    await openDelete(tester);
    await submit(tester, 'Secret123!');
    expect(find.text("Your account wasn't fully deleted. Try again."), findsOneWidget);
    expect(auth.stage, AuthStage.signedIn);
  });

  testWidgets('sign-up links to the policy in the app language', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(await buildApp(
      auth: FakeAuth(AuthStage.signedOut),
      overrides: [linkOpenerProvider.overrideWithValue((u) async => (opened..add(u)).isNotEmpty)],
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إنشاء حساب').last);
    await tester.tap(find.text('إنشاء حساب').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('signupPrivacy')));
    await tester.tap(find.byKey(const Key('signupPrivacy')));
    await tester.pumpAndSettle();
    expect(opened.single.path, '/privacy');
  });
}
