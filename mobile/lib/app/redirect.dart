import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/domain/auth_repository.dart';
import '../features/profile/domain/health_profile.dart';

const authRoutes = {'/login', '/signup', '/forgot-password'};

/// Pure routing policy. Returns the location to go to, or null to stay.
String? resolveRedirect({
  required AuthStage auth,
  required AsyncValue<ProfileBundle?> profile,
  required String location,
  bool introDone = true,
}) {
  String? to(String target) => location == target ? null : target;

  // The opening screen (logo) stays up for its minimum time first.
  if (!introDone && auth != AuthStage.passwordRecovery) return to('/splash');

  switch (auth) {
    case AuthStage.unknown:
      return to('/splash');
    case AuthStage.passwordRecovery:
      return to('/reset-password');
    case AuthStage.signedOut:
      return authRoutes.contains(location) ? null : '/login';
    case AuthStage.signedIn:
      if (profile.isLoading || profile.hasError) return to('/splash');
      if (profile.value == null) return to('/onboarding');
      const entry = {...authRoutes, '/splash', '/onboarding', '/reset-password'};
      return entry.contains(location) ? '/home' : null;
  }
}
