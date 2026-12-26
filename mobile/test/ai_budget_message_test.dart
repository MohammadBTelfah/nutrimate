import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrimate/core/network/api_failure.dart';
import 'package:nutrimate/l10n/app_localizations.dart';

void main() {
  test('the overall daily AI limit has its own message, in both languages', () {
    for (final lang in ['ar', 'en']) {
      final t = lookupAppLocalizations(Locale(lang));
      expect(failureMessage(t, const ApiFailure(ApiFailureKind.server, 'AI_BUDGET_REACHED')), t.errAiBudget);
      expect(extractionFailureMessage(t, 'AI_BUDGET_REACHED'), t.errAiBudget);
    }
  });
}
