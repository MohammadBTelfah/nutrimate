import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/supabase_auth_repository.dart';
import '../../auth/domain/auth_repository.dart';
import '../data/profile_repository.dart';
import '../domain/health_profile.dart';

/// The signed-in user's profile + estimates. Null = onboarding not done.
class ProfileController extends AsyncNotifier<ProfileBundle?> {
  @override
  Future<ProfileBundle?> build() async {
    final stage = ref.watch(authStageProvider).value;
    if (stage != AuthStage.signedIn) return null;
    return ref.read(profileRepositoryProvider).fetch();
  }

  /// Throws on failure so the form can show the error inline.
  Future<void> save(HealthProfile profile) async {
    final bundle = await ref.read(profileRepositoryProvider).save(profile);
    state = AsyncData(bundle);
  }
}

final profileControllerProvider =
    AsyncNotifierProvider<ProfileController, ProfileBundle?>(ProfileController.new);
