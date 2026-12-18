import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/app/redirect.dart';
import 'package:nutrimate/core/validation/validators.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/l10n/app_localizations.dart';

import 'fakes.dart';

void main() {
  group('number parsing', () {
    test('accepts Arabic-Indic and Persian digits', () {
      expect(parseNumber('٨٥٫٥'), 85.5);
      expect(parseNumber('۱۷۸'), 178);
      expect(parseNumber('72,3'), 72.3);
    });
    test('rejects junk', () {
      expect(parseNumber('12a'), isNull);
      expect(parseNumber('-5'), isNull);
      expect(parseNumber(''), isNull);
    });
  });

  group('validators (en)', () {
    final v = Validators(lookupAppLocalizations(const Locale('en')));
    test('email', () {
      expect(v.email('a@b.co'), isNull);
      expect(v.email('a@b'), isNotNull);
      expect(v.email('<x>@y.com'), isNotNull);
    });
    test('password strength', () {
      expect(v.newPassword('short1'), 'Use at least 8 characters');
      expect(v.newPassword('allletters'), 'Include both letters and numbers');
      expect(v.newPassword('letters123'), isNull);
      expect(v.newPassword('كلمةسر123'), isNull);
    });
    test('number range', () {
      final h = v.numberIn(100, 250);
      expect(h('١٨٠'), isNull);
      expect(h('99'), 'Must be between 100 and 250');
    });
  });

  group('redirect policy', () {
    const none = AsyncData<ProfileBundle?>(null);
    final has = AsyncData<ProfileBundle?>(ProfileBundle(sampleProfile, sampleEstimates));

    test('unknown auth → splash', () {
      expect(resolveRedirect(auth: AuthStage.unknown, profile: none, location: '/home'), '/splash');
    });
    test('signed out may only see auth routes', () {
      expect(resolveRedirect(auth: AuthStage.signedOut, profile: none, location: '/home'), '/login');
      expect(resolveRedirect(auth: AuthStage.signedOut, profile: none, location: '/signup'), isNull);
    });
    test('signed in without profile → onboarding', () {
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: none, location: '/home'), '/onboarding');
    });
    test('signed in with profile leaves entry routes', () {
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: has, location: '/login'), '/home');
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: has, location: '/onboarding'), '/home');
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: has, location: '/profile/edit'), isNull);
    });
    test('profile loading/error → splash', () {
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: const AsyncLoading(), location: '/home'), '/splash');
      expect(
        resolveRedirect(auth: AuthStage.signedIn, profile: AsyncError(Exception(), StackTrace.empty), location: '/home'),
        '/splash',
      );
    });
    test('recovery always → reset password', () {
      expect(resolveRedirect(auth: AuthStage.passwordRecovery, profile: has, location: '/home'), '/reset-password');
      // The logo screen holds every route until its minimum time is up.
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: has, location: '/splash', introDone: false), isNull);
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: has, location: '/home', introDone: false), '/splash');
      expect(resolveRedirect(auth: AuthStage.signedIn, profile: has, location: '/splash'), '/home');
    });
  });

  group('HealthProfile JSON', () {
    test('round-trips and maps very_active', () {
      final p = HealthProfile.fromJson({
        ...sampleProfile.toJson(),
        'activityLevel': 'very_active',
      });
      expect(p.activityLevel, ActivityLevel.veryActive);
      expect(p.toJson()['activityLevel'], 'very_active');
      expect(p.toJson()['dateOfBirth'], '1996-01-01');
      expect(p.toJson()['sleepTime'], '23:00');
    });
    test('never sends an owner id', () {
      final j = sampleProfile.toJson();
      expect(j.keys.where((k) => k.toLowerCase().contains('user')), isEmpty);
    });
  });
}
