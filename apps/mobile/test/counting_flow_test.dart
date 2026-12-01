import 'package:flutter/material.dart' hide Card;
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/counting/counting_controller.dart';
import 'package:poker_mind_pro/features/counting/counting_progress.dart';
import 'package:poker_mind_pro/main.dart';

import 'poker_navigation.dart';

void main() {
  testWidgets('the mini-stage count prompt asks about ranks, not all Spades', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 1, 1);
    final session = Iterable.generate(30, (seed) {
      final session = CountingSession(
        CountingStage.mini,
        seed: seed,
        clock: () => now,
      );
      while (session.phase != CountingPhase.quiz) {
        session.draw();
        session.discard(session.playerHand.first);
      }
      return session;
    }).firstWhere((session) => session.quiz is CountRemainingQuiz);
    final target = (session.quiz as CountRemainingQuiz).target;
    await tester.pumpWidget(
      PokerMindApp(
        clock: () => now,
        sessionFactory: (_, _) => session,
        countingEffect: (_) {},
      ),
    );
    await openPoker(tester);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'How many unseen cards are ${target.minimumRank!.value} or higher?',
      ),
      findsOneWidget,
    );
    expect(find.text('How many unseen cards match Spades?'), findsNothing);
    expect(find.byType(OutlinedButton), findsNWidgets(4));
  });

  testWidgets(
    'clear a drill, unlock only the next stage, and reload progress',
    (tester) async {
      final repository = MemoryCountingProgressRepository();
      final cues = <CountingCue>[];
      late CountingSession session;
      var now = DateTime.utc(2026, 1, 1);
      Widget app() => PokerMindApp(
        clock: () => now,
        progressRepository: repository,
        sessionFactory: (stage, clock) =>
            session = CountingSession(stage, seed: 9, clock: clock),
        countingEffect: cues.add,
      );
      await tester.pumpWidget(app());
      await openPoker(tester);
      expect(find.text('No streak'), findsOneWidget);
      expect(_stage(tester, '26-card challenge').onTap, isNull);
      expect(_stage(tester, '52-card mastery').onTap, isNull);
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      await _reachQuiz(tester, session);
      expect(find.text('Ba-dum!'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNWidgets(4));
      now = now.add(const Duration(seconds: 1));
      await _answer(tester, session.quiz!.answerIndex);
      expect(find.text('Correct!'), findsOneWidget);
      await _finish(tester, session);
      expect(find.text('Stage cleared'), findsOneWidget);
      expect(find.text('3 of 3 stars'), findsOneWidget);
      expect(cues, containsAllInOrder([CountingCue.quiz, CountingCue.correct]));
      await tester.tap(find.text('Back to training'));
      await tester.pumpAndSettle();
      expect(find.text('1-day streak'), findsOneWidget);
      expect(_stage(tester, '26-card challenge').onTap, isNotNull);
      expect(_stage(tester, '52-card mastery').onTap, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(app());
      await openPoker(tester);
      expect(_stage(tester, '26-card challenge').onTap, isNotNull);
      expect(find.text('3 of 3 stars'), findsOneWidget);
      expect(find.text('1-day streak'), findsOneWidget);
    },
  );

  testWidgets(
    'timeout spends one heart, opens review, and refills on the clock',
    (tester) async {
      final repository = MemoryCountingProgressRepository();
      var now = DateTime.utc(2026, 1, 1);
      late CountingSession session;
      await tester.pumpWidget(
        PokerMindApp(
          clock: () => now,
          progressRepository: repository,
          sessionFactory: (stage, clock) =>
              session = CountingSession(stage, seed: 9, clock: clock),
          countingEffect: (_) {},
        ),
      );
      await openPoker(tester);
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      await _reachQuiz(tester, session);
      expect(find.text('15 seconds left'), findsOneWidget);
      now = now.add(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('10 seconds left'), findsOneWidget);
      expect((await repository.load()).energy.hearts, 5);
      now = session.quizDeadline!;
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Time’s up'), findsOneWidget);
      expect(find.text('Where you saw those cards'), findsOneWidget);
      expect(find.text('You lost one heart.'), findsOneWidget);
      expect((await repository.load()).energy.hearts, 4);
      await _finish(tester, session);
      await tester.tap(find.text('Back to training'));
      await tester.pumpAndSettle();
      expect(find.text('4/5 hearts'), findsOneWidget);
      expect(_stage(tester, '26-card challenge').onTap, isNull);
      await tester.tap(find.text('4/5 hearts'));
      await tester.pumpAndSettle();
      expect(find.text('Next heart in 30:00'), findsOneWidget);
      now = now.add(EnergyMeter.refillInterval);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Your hearts are full.'), findsOneWidget);
    },
  );
}

ListTile _stage(WidgetTester tester, String title) =>
    tester.widget(find.widgetWithText(ListTile, title));

Future<void> _reachQuiz(WidgetTester tester, CountingSession session) async {
  while (session.phase != CountingPhase.quiz) {
    await _takeTurn(tester, session);
  }
}

Future<void> _takeTurn(WidgetTester tester, CountingSession session) async {
  await tester.tap(find.text('Draw a card'));
  await tester.pump();
  await tester.tap(
    find.byKey(ValueKey(session.playerHand.first)).hitTestable().first,
  );
  await tester.pumpAndSettle();
}

Future<void> _answer(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(ValueKey('counting-choice-$index')));
  await tester.pumpAndSettle();
}

Future<void> _finish(WidgetTester tester, CountingSession session) async {
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
  while (session.phase != CountingPhase.complete) {
    await _takeTurn(tester, session);
  }
}
