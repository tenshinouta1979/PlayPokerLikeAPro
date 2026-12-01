import 'package:flutter/material.dart' hide Card;
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/counting/counting_progress.dart';
import 'package:poker_mind_pro/features/shared/playing_card.dart';
import 'package:poker_mind_pro/main.dart';

import 'poker_navigation.dart';

void main() {
  testWidgets('Hi-Lo is locked until every equity lesson clears', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      PokerMindApp(progressRepository: _progress(PuzzleGrade.c)),
    );
    await openPoker(tester);
    final locked = find.text('Clear all Chapter 2 stages to unlock.');
    await tester.ensureVisible(locked);
    expect(locked, findsOneWidget);
    expect(find.text('1 deck'), findsNothing);
  });

  testWidgets('paced cards, counts, timeout, saved stars and next deck', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var now = DateTime.utc(2026);
    final repository = _progress(PuzzleGrade.b);
    await tester.pumpWidget(
      PokerMindApp(progressRepository: repository, clock: () => now),
    );
    await openPoker(tester);
    final oneDeck = find.widgetWithText(ListTile, '1 deck');
    final twoDecks = find.widgetWithText(ListTile, '2 decks');
    await tester.ensureVisible(oneDeck);
    expect(tester.widget<ListTile>(twoDecks).onTap, isNull);
    await tester.tap(oneDeck);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start dealing'));
    await tester.pump();
    expect(find.text('Cards left in the shoe: 51'), findsOneWidget);
    var running = 0;
    for (var checkpoint = 1; checkpoint <= 4; checkpoint++) {
      for (var card = 0; card < 6; card++) {
        running += tester
            .widget<PlayingCard>(find.byType(PlayingCard))
            .card!
            .hiLoValue;
        await tester.pump(const Duration(milliseconds: 650));
      }
      expect(find.byType(PlayingCard), findsNothing);
      expect(find.text('15 seconds left'), findsOneWidget);
      expect(
        find.text(
          checkpoint.isOdd
              ? 'What is the running count?'
              : 'What is the true count?',
        ),
        findsOneWidget,
      );
      if (checkpoint == 4) {
        now = now.add(const Duration(seconds: 5));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('10 seconds left'), findsOneWidget);
        now = now.add(const Duration(seconds: 10));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Time’s up'), findsOneWidget);
        expect((await repository.load()).energy.hearts, 4);
      } else {
        final count = checkpoint.isOdd
            ? running
            : (running / ((52 - checkpoint * 6) / 52)).round();
        await tester.enterText(find.byType(TextField), '$count');
        await tester.pump();
        await tester.tap(find.text('Lock answer'));
        await tester.pump();
        expect(find.text('Correct!'), findsOneWidget);
      }
      await tester.tap(find.text('Continue'));
      await tester.pump();
    }
    expect(find.text('3 of 4 correct'), findsOneWidget);
    expect((await repository.load()).hiLoStars, {HiLoStage.oneDeck: 2});
    await tester.tap(find.text('Back to training'));
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(twoDecks).onTap, isNotNull);
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, '3 decks')).onTap,
      isNull,
    );
  });
}

MemoryCountingProgressRepository _progress(PuzzleGrade lastGrade) =>
    MemoryCountingProgressRepository(
      initial: CountingProgress(
        stars: {for (final stage in CountingStage.values) stage: 2},
        equityGrades: {
          for (final stage in EquityStage.values)
            stage: stage == EquityStage.values.last ? lastGrade : PuzzleGrade.b,
        },
      ),
    );
