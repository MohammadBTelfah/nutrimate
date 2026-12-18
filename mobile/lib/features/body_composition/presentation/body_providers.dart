import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/presentation/profile_controller.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/body_reports_repository.dart';
import '../domain/body_report.dart';

final reportsListProvider = FutureProvider.autoDispose<List<BodyReport>>(
  (ref) => ref.watch(bodyReportsRepositoryProvider).list(),
);

final reportProvider = FutureProvider.autoDispose.family<BodyReport, String>(
  (ref, id) => ref.watch(bodyReportsRepositoryProvider).get(id),
);

void invalidateReports(WidgetRef ref, [String? id]) {
  ref.invalidate(reportsListProvider);
  if (id != null) ref.invalidate(reportProvider(id));
  // A new visit can change the profile weight and so the calorie estimate.
  ref.invalidate(profileControllerProvider);
  ref.invalidate(dashboardProvider);
}
