import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimate/core/network/api_failure.dart';
import 'package:nutrimate/features/ai_assistant/data/assistant_repository.dart';
import 'package:nutrimate/features/ai_assistant/domain/assistant.dart';
import 'package:nutrimate/features/auth/domain/auth_repository.dart';
import 'package:nutrimate/features/body_composition/domain/body_report.dart';
import 'package:nutrimate/features/nutrition_plans/data/plan_file_picker.dart';
import 'package:nutrimate/features/profile/domain/health_profile.dart';
import 'package:nutrimate/features/tracking/domain/tracking.dart';

import 'fakes.dart';
import 'plans_test.dart' show FakePlans;
import 'tracking_test.dart' show tapKey;

class FakeAssistant implements AssistantRepository {
  final swaps = <String>[];

  @override
  Future<FoodSwapResult> foodSwap({required String food, double? amount, String? unit, required String lang}) async {
    swaps.add(food);
    return FoodSwapResult(food: food, originalCalories: 130, originalProteinG: 25, options: const [
      SwapOption(name: 'Eggs', amount: 2, unit: 'piece', nutrients: Nutrients(calories: 140, proteinG: 12), note: 'Boiled'),
    ]);
  }

  PhotoEstimate photo = const PhotoEstimate(isFood: true, items: [
    PhotoItem(name: 'Rice', grams: 150, nutrients: Nutrients(calories: 195, proteinG: 4, carbsG: 42, fatG: 0.5), confidence: 'medium'),
    PhotoItem(name: 'Chicken', grams: 100, nutrients: Nutrients(calories: 165), confidence: 'high'),
  ], warnings: ['Oil is not visible']);
  Object? error;
  final chats = <List<ChatMessage>>[];
  String? photoLang;
  WeeklyInsight insight = const WeeklyInsight(
    stats: WeeklyStats(from: '2026-12-11', to: '2026-12-17', daysWithRecords: 3, plannedMeals: 10, eatenPlanned: 6, extraMeals: 1, avgCaloriesRecorded: 1800, itemsWithoutCalories: 2),
    summary: WeeklySummary(headline: 'A steady week', wins: ['Ate most planned meals'], focus: ['Record dinners'], tip: 'Prep lunch the night before'),
  );

  @override
  Future<PhotoEstimate> mealPhoto(Uint8List bytes, String filename, String lang) async {
    photoLang = lang;
    if (error != null) throw error!;
    return photo;
  }

  @override
  Future<String> chat(List<ChatMessage> messages, {required String date, String? time, required String lang}) async {
    chats.add(List.of(messages));
    if (error != null) throw error!;
    return 'Reply ${chats.length}';
  }

  final explained = <String>[];
  @override
  Future<ReportExplanation> explainReport(String reportId, String lang) async {
    explained.add(reportId);
    if (error != null) throw error!;
    return ReportExplanation(lang: lang, previousId: 'v1', headline: 'You lost fat and kept muscle', changes: ['Fat mass went down by 1.2 kg'], meaning: ['Body fat is above the printed range'], focus: ['Keep protein']);
  }

  @override
  Future<WeeklyInsight> insights({required String to, required String lang}) async {
    if (error != null) throw error!;
    return insight;
  }
}

class _PhotoPicker implements PlanFilePicker {
  @override
  Future<PickedFile?> pick(PlanFileSource source) async => (bytes: Uint8List.fromList([0xff, 0xd8, 0xff]), name: 'meal.jpg');
}

Future<FakeTracking> open(WidgetTester tester, FakeAssistant assistant) async {
  tester.view.physicalSize = const Size(1080, 2600);
  tester.view.devicePixelRatio = 1.5;
  addTearDown(tester.view.reset);
  final tracking = FakeTracking();
  await tester.pumpWidget(await buildApp(
    auth: FakeAuth(AuthStage.signedIn),
    profiles: FakeProfiles(bundle: ProfileBundle(sampleProfile, sampleEstimates)),
    plans: FakePlans([]),
    picker: _PhotoPicker(),
    tracking: tracking,
    assistant: assistant,
    prefs: {'app_locale': 'en'},
  ));
  await tester.pumpAndSettle();
  return tracking;
}

void main() {
  testWidgets('meal photo: review estimates, untick one, edit, save as estimate', (tester) async {
    final assistant = FakeAssistant();
    final tracking = await open(tester, assistant);
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'logExtraMeal');
    await tester.enterText(find.byKey(const Key('logName')), 'Lunch');
    await tapKey(tester, 'addFromPhoto');
    await tapKey(tester, 'photoGallery');

    expect(assistant.photoLang, 'en');
    expect(find.byKey(const Key('photoEstimateNote')), findsOneWidget);
    expect(find.text('Oil is not visible'), findsOneWidget);
    expect(find.text('Rice · ~150 g'), findsOneWidget);
    await tapKey(tester, 'photoItem1');
    await tapKey(tester, 'addSelected');

    expect(find.byKey(const Key('item0')), findsOneWidget);
    expect(find.byKey(const Key('item1')), findsNothing);
    await tester.tap(find.byKey(const Key('item0')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('nKcal')), '210');
    await tapKey(tester, 'manualAdd');
    await tapKey(tester, 'saveLog');

    final item = tracking.drafts.single.items.single;
    expect(item.toJson(), {'name': 'Rice', 'amount': 150.0, 'unit': 'g', 'calories': 210.0, 'proteinG': 4.0, 'carbsG': 42.0, 'fatG': 0.5, 'basis': 'estimate'});
  });

  testWidgets('meal photo limit shows a clear message', (tester) async {
    final assistant = FakeAssistant()..error = const ApiFailure(ApiFailureKind.rateLimited, 'AI_DAILY_LIMIT');
    await open(tester, assistant);
    await tapKey(tester, 'openSchedule');
    await tapKey(tester, 'logExtraMeal');
    await tapKey(tester, 'addFromPhoto');
    await tapKey(tester, 'photoCamera');
    expect(find.textContaining("today's limit"), findsOneWidget);
  });

  testWidgets('assistant chat sends the conversation and keeps the text on failure', (tester) async {
    final assistant = FakeAssistant();
    await open(tester, assistant);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_assistant');
    expect(find.byKey(const Key('assistantIntro')), findsOneWidget);

    await tapKey(tester, 'suggest0');
    expect(find.text('Reply 1'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('chatInput')), 'And dinner?');
    await tapKey(tester, 'chatSend');
    expect(assistant.chats.last.map((m) => (m.fromUser, m.text)).toList(),
        [(true, 'What is left for me to eat today?'), (false, 'Reply 1'), (true, 'And dinner?')]);

    assistant.error = const ApiFailure(ApiFailureKind.server, 'AI_UNAVAILABLE');
    await tester.enterText(find.byKey(const Key('chatInput')), 'Snack ideas?');
    await tapKey(tester, 'chatSend');
    expect(find.byKey(const Key('chatError')), findsOneWidget);
    expect(find.byKey(const Key('msg4')), findsNothing);
    expect(find.text('Snack ideas?'), findsOneWidget); // back in the input
  });

  testWidgets('weekly summary shows the AI text and the counted numbers', (tester) async {
    final assistant = FakeAssistant();
    await open(tester, assistant);
    await tapKey(tester, 'openMenu');
    await tapKey(tester, 'nav_weekly');
    await tapKey(tester, 'makeSummary');
    expect(find.text('A steady week'), findsOneWidget);
    expect(find.text('Record dinners'), findsOneWidget);
    expect(find.text('6 of 10'), findsOneWidget);
    expect(find.textContaining('2 items have no calories'), findsOneWidget);

    assistant.insight = const WeeklyInsight(stats: WeeklyStats(from: '2026-12-11', to: '2026-12-17'));
    await tapKey(tester, 'makeSummary');
    expect(find.byKey(const Key('noWeekRecords')), findsOneWidget);
  });
}
