import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/features/ai_assistant/presentation/assistant_screen.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/onboarding/presentation/onboarding_screen.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';

import 'fakes.dart';

void main() {
  test('assistant replies show **bold** without the stars', () {
    final spans = boldSpans('You drank **750 ml**\n- **Tip:** 2 * 3');
    expect(spans.map((s) => s.text), ['You drank ', '750 ml', '\n- ', 'Tip:', ' 2 * 3']);
    expect([for (final s in spans) s.style?.fontWeight == FontWeight.bold], [false, true, false, true, false]);
    expect(boldSpans('an open ** star').map((s) => s.text), ['an open ** star']);
  });

  for (final lang in ['ar', 'en']) {
    testWidgets('the birth date shows its year: $lang', (tester) async {
      await tester.pumpWidget(await buildApp(
        auth: FakeAuth(AuthStage.signedIn),
        profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
        prefs: {'app_locale': lang},
      ));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute<void>(builder: (_) => OnboardingScreen(initial: sampleProfile)));
      await tester.pumpAndSettle();
      final shown = tester
          .widgetList<Text>(find.descendant(of: find.byKey(const Key('dob')), matching: find.byType(Text)))
          .map((t) => t.data)
          .join(' ');
      final latin = shown.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}');
      expect(latin, contains('${sampleProfile.dateOfBirth.year}'));
    });
  }
}
