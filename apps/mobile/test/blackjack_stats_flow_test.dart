import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/data/blackjack_stats_repository.dart';
import 'package:poker_mind_pro/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_navigation.dart';

class _Preferences implements SharedPreferencesAsync {
  final _values = <String, String>{};

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('finish a table, play a scored Daily, and retry as practice', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = _Preferences();
    final stats = LocalBlackjackStatsRepository(prefs);
    final now = DateTime.utc(2026, 1, 2, 12);
    await tester.pumpWidget(
      PokerMindApp(
        blackjackStats: stats,
        clock: () => now,
        blackjackSession: BlackjackSession(shoe: BlackjackShoe(seed: 8)),
      ),
    );
    await openBlackjack(tester);

    Future<void> play({bool daily = false}) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      await tester.pumpAndSettle();
      if (daily) {
        expect(find.text('Count Pulse'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }
    }

    await play();
    await tester.tap(find.text('End session'));
    await tester.pumpAndSettle();
    expect(find.text('Session summary'), findsOneWidget);
    expect(stats.records.lifetime.hands, 1);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily · Ready'));
    await tester.pumpAndSettle();
    expect(find.text('Scored attempt'), findsOneWidget);
    for (var n = 0; n < BlackjackDaily.hands; n++) {
      await play(daily: true);
    }
    expect(find.textContaining('Score:'), findsOneWidget);
    final score = stats.records.dailyLeaders.single.dailyScore;
    await tester.tap(find.text('Play again'));
    await tester.pumpAndSettle();
    expect(find.text('Daily · Practice'), findsOneWidget);
    for (var n = 0; n < BlackjackDaily.hands; n++) {
      await play(daily: true);
    }
    expect(stats.records.dailyLeaders.single.dailyScore, score);
    expect(stats.records.lifetime.hands, 9);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Daily · Completed'), findsOneWidget);
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(find.text('Lifetime skills'), findsOneWidget);
    expect(find.text('1-day daily streak'), findsOneWidget);
    final restored = LocalBlackjackStatsRepository(prefs);
    await restored.load();
    expect(restored.records.recent.length, 3);
    expect(restored.records.dailyLeaders.single.dailyScore, score);
    expect(await restored.claimDaily(BlackjackDaily(now).key), false);
  });
}
