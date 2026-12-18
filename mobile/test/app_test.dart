import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/core/network/api_failure.dart';
import 'package:nutrimate/core/theme/app_colors.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';

import 'fakes.dart';

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('signed out → login screen in Arabic RTL', (tester) async {
    await tester.pumpWidget(await buildApp(auth: FakeAuth(AuthStage.signedOut)));
    await tester.pumpAndSettle();

    expect(find.text('أهلًا بعودتك'), findsOneWidget);
    expect(Directionality.of(tester.element(find.byType(Scaffold))), TextDirection.rtl);
  });

  testWidgets('language toggle switches to English LTR', (tester) async {
    await tester.pumpWidget(await buildApp(auth: FakeAuth(AuthStage.signedOut)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('switchLanguage')));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(Directionality.of(tester.element(find.byType(Scaffold))), TextDirection.ltr);
  });

  testWidgets('login validates locally before calling auth', (tester) async {
    final auth = FakeAuth(AuthStage.signedOut);
    await tester.pumpWidget(await buildApp(auth: auth, prefs: {'app_locale': 'en'}));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('loginEmail')), 'not-an-email');
    await tester.tap(find.byKey(const Key('loginSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('This field is required'), findsOneWidget);
    expect(auth.calls, isEmpty);
  });

  testWidgets('login shows localized error on bad credentials', (tester) async {
    final auth = FakeAuth(AuthStage.signedOut)..signInError = const AuthFailure(AuthFailureKind.invalidCredentials);
    await tester.pumpWidget(await buildApp(auth: auth));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('loginEmail')), 'a@b.co');
    await tester.enterText(find.byKey(const Key('loginPassword')), 'secret123');
    await tester.tap(find.byKey(const Key('loginSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('البريد الإلكتروني أو كلمة المرور غير صحيحة'), findsOneWidget);
  });

  testWidgets('successful login without profile → onboarding', (tester) async {
    final auth = FakeAuth(AuthStage.signedOut);
    await tester.pumpWidget(await buildApp(auth: auth, prefs: {'app_locale': 'en'}));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('loginEmail')), 'a@b.co');
    await tester.enterText(find.byKey(const Key('loginPassword')), 'secret123');
    await tester.tap(find.byKey(const Key('loginSubmit')));
    await tester.pumpAndSettle();

    expect(find.text('Your health profile'), findsOneWidget);
    expect(find.byKey(const Key('fullName')), findsOneWidget);
  });

  testWidgets('onboarding step 1 blocks on missing fields', (tester) async {
    tall(tester);
    await tester.pumpWidget(await buildApp(auth: FakeAuth(AuthStage.signedIn), prefs: {'app_locale': 'en'}));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('height')), '٤٠');
    await tester.tap(find.byKey(const Key('step0Next')));
    await tester.pumpAndSettle();

    expect(find.text('Must be between 100 and 250'), findsOneWidget);
    expect(find.text('This field is required'), findsWidgets);
    // Still on step 1: step 2's controls are not visible.
    expect(find.byKey(const Key('step1Next')).hitTestable(), findsNothing);
  });

  testWidgets('signed in with profile → home shows server estimates', (tester) async {
    tall(tester);
    final profiles = FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates));
    await tester.pumpWidget(await buildApp(auth: FakeAuth(AuthStage.signedIn), profiles: profiles, prefs: {'app_locale': 'en'}));
    await tester.pumpAndSettle();

    expect(find.text('Hello, Sami'), findsOneWidget);
    expect(find.text('2,260 kcal'), findsOneWidget);
    expect(find.textContaining('not a medical diagnosis'), findsOneWidget);
  });

  testWidgets('sign out returns to login', (tester) async {
    final profiles = FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates));
    await tester.pumpWidget(await buildApp(auth: FakeAuth(AuthStage.signedIn), profiles: profiles, prefs: {'app_locale': 'en'}));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('openMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signOut')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('profile load failure shows retry, then recovers', (tester) async {
    final profiles = FakeProfiles(error: const ApiFailure(ApiFailureKind.network));
    await tester.pumpWidget(await buildApp(auth: FakeAuth(AuthStage.signedIn), profiles: profiles, prefs: {'app_locale': 'en'}));
    await tester.pumpAndSettle();

    expect(find.text('No connection. Check your internet and try again.'), findsOneWidget);
    profiles
      ..error = null
      ..bundle = ProfileBundle(sampleProfile, sampleEstimates);
    await tester.tap(find.byKey(const Key('retryProfile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calorieTarget')), findsOneWidget);
  });

  testWidgets('password recovery deep link → reset screen', (tester) async {
    final auth = FakeAuth(AuthStage.signedOut);
    await tester.pumpWidget(await buildApp(auth: auth, prefs: {'app_locale': 'en'}));
    await tester.pumpAndSettle();
    auth.emit(AuthStage.passwordRecovery);
    await tester.pumpAndSettle();
    expect(find.text('Set a new password'), findsOneWidget);
  });

  testWidgets('theme uses owner palette', (tester) async {
    await tester.pumpWidget(await buildApp(auth: FakeAuth(AuthStage.signedOut)));
    await tester.pumpAndSettle();
    final theme = Theme.of(tester.element(find.byType(Scaffold)));
    expect(theme.scaffoldBackgroundColor, AppColors.primary);
    expect(theme.colorScheme.primary, AppColors.secondary);
    expect(theme.colorScheme.secondary, AppColors.accent);
  });
}
