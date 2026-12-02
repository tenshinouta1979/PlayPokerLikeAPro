import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/data/blackjack_run_store.dart';
import 'package:poker_mind_pro/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_navigation.dart';

class _Preferences implements SharedPreferencesAsync {
  final values = <String, String>{};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('play a table and reload the perk reward at phone width', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final preferences = _Preferences();
    final run = BlackjackRun(100, short: true);
    final store = BlackjackRunStore(preferences)..run = run;
    await tester.pumpWidget(PokerMindApp(blackjackRuns: store));
    await openBlackjack(tester);
    expect(find.text('Practice'), findsOneWidget);
    await tester.tap(find.text('Start Run'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1-Deck Rookie Table'));
    await tester.pumpAndSettle();
    for (var hand = 0; hand < 2; hand++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      for (var n = 0; n < 8; n++) {
        await tester.pump(const Duration(milliseconds: 220));
        if (find.text('Count Pulse').evaluate().isNotEmpty) break;
      }
    }
    expect(find.text('Count Pulse'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(find.text('Choose a perk'), findsOneWidget);
    final restored = BlackjackRunStore(preferences);
    await restored.load();
    expect(restored.run!.reward, true);
    expect(restored.run!.hands, 2);
    expect(restored.run!.countAnswers, 1);
    expect(restored.run!.wagerAccuracy, 100);
  });
}
