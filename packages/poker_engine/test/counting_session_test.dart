import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test(
      'every stage deals hidden hands, triggers once in range and exhausts deck',
      () {
    final types = <Type>{};
    for (final stage in CountingStage.values) {
      for (var seed = 0; seed < 64; seed++) {
        final session = CountingSession(stage, seed: seed);
        expect(session.remaining, stage.cards.length - 4);
        expect(session.playerHand, hasLength(2));
        expect(session.opponentHandSize, 2);
        var quizzes = 0;
        var playerTurns = 0;
        while (session.phase != CountingPhase.complete) {
          switch (session.phase) {
            case CountingPhase.draw:
              session.draw();
              expect(session.playerHand, hasLength(3));
            case CountingPhase.discard:
              session.discard(session.playerHand.first);
              expect(session.playerHand, hasLength(2));
              playerTurns++;
            case CountingPhase.quiz:
              final question = session.quiz!;
              types.add(question.runtimeType);
              quizzes++;
              expect((session.deckSize - session.remaining) / session.deckSize,
                  inInclusiveRange(.4, .75));
              expect(question.choiceCount, 4);
              expect(() => session.draw(), throwsStateError);
              session.answer(question.answerIndex);
            case CountingPhase.review:
              expect(session.review!.outcome, QuizOutcome.correct);
              session.continueAfterReview();
            case CountingPhase.complete:
              fail('Unexpected completion within a turn.');
          }
        }
        expect(quizzes, 1);
        expect(session.result!.stars, 3);
        expect(session.result!.passed, isTrue);
        expect(session.result!.score, 100 + 10 * playerTurns);
        expect(session.remaining, 0);
      }
    }
    expect(types, {CountRemainingQuiz, MostLikelyQuiz});
  });

  test('incorrect answer reports first sightings and does not pass the stage',
      () {
    final session = CountingSession(CountingStage.mini, seed: 9);
    final sights = <Card, int>{for (final card in session.playerHand) card: 0};
    while (session.phase != CountingPhase.quiz) {
      final turn = session.turn;
      session.draw();
      sights[session.playerHand.last] = turn;
      final discard = session.playerHand.first;
      session.discard(discard);
      if (session.discardTop != discard) sights[session.discardTop!] = turn + 1;
    }
    final question = session.quiz!;
    session.answer((question.answerIndex + 1) % question.choiceCount);
    expect(session.review!.outcome, QuizOutcome.incorrect);
    expect({
      for (final sight in session.review!.sightings) sight.card: sight.turn,
    }, {
      for (final entry in sights.entries)
        if (question.reviewTarget.matches(entry.key)) entry.key: entry.value,
    });
    _finish(session);
    expect(session.result!.stars, 1);
    expect(session.result!.passed, isFalse);
  });

  test('quiz honors stage timing, and submissions at the deadline time out',
      () {
    var now = DateTime.utc(2026);
    final slow = CountingSession(CountingStage.mini, seed: 4, clock: () => now);
    _reachQuiz(slow);
    expect(slow.quizTimeRemaining, const Duration(seconds: 15));
    now = now.add(const Duration(milliseconds: 6001));
    expect(slow.expireQuiz(), isFalse);
    slow.answer(slow.quiz!.answerIndex);
    _finish(slow);
    expect(slow.result!.stars, 2);
    final timed =
        CountingSession(CountingStage.full, seed: 4, clock: () => now);
    _reachQuiz(timed);
    expect(timed.quizTimeRemaining, const Duration(seconds: 9));
    now = timed.quizDeadline!;
    timed.answer(timed.quiz!.answerIndex);
    expect(timed.review!.outcome, QuizOutcome.timedOut);
    expect(timed.expireQuiz(), isFalse);
    final automatic =
        CountingSession(CountingStage.half, seed: 4, clock: () => now);
    _reachQuiz(automatic);
    expect(automatic.quizTimeRemaining, const Duration(seconds: 12));
    now = automatic.quizDeadline!;
    expect(automatic.expireQuiz(), isTrue);
    expect(automatic.review!.outcome, QuizOutcome.timedOut);
  });

  test('a correct answer at six seconds still earns the speed bonus', () {
    var now = DateTime.utc(2026);
    final session =
        CountingSession(CountingStage.mini, seed: 4, clock: () => now);
    _reachQuiz(session);
    now = now.add(const Duration(seconds: 6));
    session.answer(session.quiz!.answerIndex);
    _finish(session);
    expect(session.result!.stars, 3);
  });

  test('energy spends, refills on schedule across reloads and caps at five',
      () {
    var now = DateTime.utc(2026);
    final meter = EnergyMeter(clock: () => now);
    for (var i = 0; i < 5; i++) {
      expect(meter.spendHeart(), isTrue);
    }
    expect(meter.spendHeart(), isFalse);
    final saved = meter.state;
    now = now.add(const Duration(minutes: 29));
    final restored = EnergyMeter(initial: saved, clock: () => now);
    expect(restored.state.hearts, 0);
    now = now.add(const Duration(minutes: 31));
    expect(restored.state.hearts, 2);
    expect(restored.state.refillsAt, now.add(const Duration(minutes: 30)));
    expect(restored.spendHeart(), isTrue);
    now = now.add(const Duration(hours: 12));
    expect(restored.state.hearts, 5);
    expect(restored.state.refillsAt, isNull);
  });
}

void _reachQuiz(CountingSession session) {
  while (session.phase != CountingPhase.quiz) {
    session.draw();
    session.discard(session.playerHand.first);
  }
}

void _finish(CountingSession session) {
  session.continueAfterReview();
  while (session.phase != CountingPhase.complete) {
    session.draw();
    session.discard(session.playerHand.first);
  }
}
