import 'package:flutter/material.dart' hide Card;
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/counting/counting_progress.dart';
import 'package:poker_mind_pro/main.dart';

import 'poker_navigation.dart';

void main() {
  testWidgets('Chapter 2 stays locked until all three counting stages clear', (
    tester,
  ) async {
    final repository = MemoryCountingProgressRepository(
      initial: CountingProgress(
        stars: {
          CountingStage.mini: 3,
          CountingStage.half: 2,
          CountingStage.full: 1,
        },
      ),
    );
    await tester.pumpWidget(PokerMindApp(progressRepository: repository));
    await openPoker(tester);
    expect(find.text('Clear all Chapter 1 stages to unlock.'), findsOneWidget);
    expect(find.text('2-1 · Counting outs'), findsNothing);
  });

  testWidgets(
    'practice shows HUD, reveals exact draw odds and saves a ten-question result',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _unlocked();
      await tester.pumpWidget(
        PokerMindApp(
          progressRepository: repository,
          equityPuzzleFactory: (stage) => List.filled(10, _flush(stage)),
        ),
      );
      await openPoker(tester);
      await _open(tester, 'Practice');
      expect(find.text('[1/10]'), findsOneWidget);
      expect(find.text('Flop → Turn · 47 unseen'), findsOneWidget);
      expect(
        find.text('What are the odds of completing a flush on the next card?'),
        findsOneWidget,
      );
      for (var i = 1; i <= 10; i++) {
        if (i != 10) {
          tester.widget<Slider>(find.byType(Slider)).onChanged!(19.1);
          await tester.pump();
          if (i == 1) {
            await tester.tap(find.text('+1%'));
            await tester.pump();
            expect(find.text('20.1%'), findsOneWidget);
            await tester.tap(find.text('−1%'));
            await tester.pump();
          }
        }
        await tester.tap(find.text('Lock answer'));
        await tester.pumpAndSettle();
        if (i == 1) {
          expect(find.text('Your answer: 19.1%'), findsOneWidget);
          expect(find.text('Exact answer: 19.15%'), findsOneWidget);
          expect(
            find.text('9 outs ÷ 47 unseen cards = 19.15%.'),
            findsOneWidget,
          );
        }
        await tester.tap(find.text(i == 10 ? 'See result' : 'Next question'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Equity stage complete'), findsOneWidget);
      expect(find.text('Grade S'), findsOneWidget);
      expect(find.text('3 of 3 stars'), findsOneWidget);
      await tester.tap(find.text('Back to training'));
      await tester.pumpAndSettle();
      final saved = await repository.load();
      expect(saved.energy.hearts, 4);
      expect(saved.equityGrades[EquityStage.outs], PuzzleGrade.s);
      final next = find.widgetWithText(ListTile, '2-2 · Rule of 2 and 4');
      expect(tester.widget<ListTile>(next).onTap, isNotNull);
    },
  );

  testWidgets('exam hides HUD and an outs question uses a numeric stepper', (
    tester,
  ) async {
    await tester.pumpWidget(
      PokerMindApp(
        progressRepository: _unlocked(),
        equityPuzzleFactory: (stage) =>
            List.filled(10, _flush(stage, counts: true)),
      ),
    );
    await openPoker(tester);
    await _open(tester, 'Exam');
    expect(find.text('Flop → Turn · 47 unseen'), findsNothing);
    expect(find.byType(Slider), findsNothing);
    expect(find.text('0 outs'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.byTooltip('Add one out'));
      await tester.pump();
    }
    await tester.tap(find.text('Lock answer'));
    await tester.pumpAndSettle();
    expect(find.text('Exact answer: 9 outs'), findsOneWidget);
    expect(find.text('Grade A'), findsOneWidget);
  });
}

Future<void> _open(WidgetTester tester, String mode) async {
  final tile = find.text('2-1 · Counting outs');
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, mode));
  await tester.pumpAndSettle();
}

MemoryCountingProgressRepository _unlocked() =>
    MemoryCountingProgressRepository(
      initial: CountingProgress(
        stars: {for (final stage in CountingStage.values) stage: 2},
      ),
    );

EquityPuzzle _flush(EquityStage stage, {bool counts = false}) => EquityPuzzle(
  stage: stage,
  question: counts ? EquityQuestion.outsCount : EquityQuestion.hitNext,
  draw: DrawKind.flush,
  hero: const [Card(Suit.hearts, Rank.ace), Card(Suit.hearts, Rank.jack)],
  board: const [
    Card(Suit.hearts, Rank.king),
    Card(Suit.hearts, Rank.eight),
    Card(Suit.clubs, Rank.two),
  ],
);
