import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../../core/locale/locale_controller.dart';
import '../../l10n/app_localizations.dart';
import '../fasting/domain/fast.dart';
import '../fasting/presentation/fasting_screen.dart';
import '../tracking/presentation/tracking_providers.dart';

const homeWidgetProvider = 'com.nutrimate.nutrimate.NutriMateWidget';

/// The two lines the Android home-screen widget shows.
({String water, String fast}) widgetLines(
  AppLocalizations t, {
  required int waterMl,
  int? waterGoalMl,
  ({bool fasting, DateTime until})? fast,
}) {
  final nf = NumberFormat('#,##0', t.localeName);
  final time = fast == null ? null : DateFormat.jm(t.localeName).format(fast.until);
  return (
    water: waterGoalMl == null
        ? t.widgetWater(t.mlValue(nf.format(waterMl)))
        : t.widgetWater('${nf.format(waterMl)} / ${t.mlValue(nf.format(waterGoalMl))}'),
    fast: fast == null ? t.widgetNoFast : (fast.fasting ? t.widgetFasting(time!) : t.eatingWindowUntil(time!)),
  );
}

/// Writes the lines to the widget's storage and redraws it (Android only; a no-op elsewhere).
final homeWidgetWriterProvider = Provider<Future<void> Function(String water, String fast)>((_) => (water, fast) async {
      if (!Platform.isAndroid) return;
      await HomeWidget.saveWidgetData<String>('water_line', water);
      await HomeWidget.saveWidgetData<String>('fast_line', fast);
      await HomeWidget.updateWidget(qualifiedAndroidName: homeWidgetProvider);
    });

/// Keeps the widget in step with today's water and the fasting state. Watched while signed in.
final homeWidgetSyncProvider = Provider.autoDispose<void>((ref) {
  final dash = ref.watch(dashboardProvider).value;
  final fasting = ref.watch(fastingProvider).value;
  if (dash == null) return;
  final t = lookupAppLocalizations(ref.watch(localeControllerProvider));
  final lines = widgetLines(
    t,
    waterMl: dash.waterMl,
    waterGoalMl: dash.waterGoalMl,
    fast: fasting == null ? null : fastingStatus(fasting, ref.read(clockProvider)()),
  );
  unawaited(ref.read(homeWidgetWriterProvider)(lines.water, lines.fast).catchError((_) {}));
});
