import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  for (final stage in HiLoStage.values) {
    test('${stage.deckCount} decks deal seeded cards and alternate counts', () {
      final session = HiLoSession(stage, seed: 8);
      final deck = DeckManager(deckCount: stage.deckCount, seed: 8);
      var running = 0;
      expect(session.remaining, 52 * stage.deckCount);
      for (var checkpoint = 1;
          checkpoint <= HiLoSession.checkpointCount;
          checkpoint++) {
        for (var i = 0; i < stage.cardsPerCheckpoint; i++) {
          session.deal();
          final card = deck.deal();
          expect(session.visibleCard, card);
          running += card.hiLoValue;
        }
        expect(session.phase, HiLoPhase.dealing);
        session.deal();
        expect(session.phase, HiLoPhase.question);
        expect(session.visibleCard, isNull);
        expect(session.answer, isNull);
        expect(session.remaining, deck.remaining);
        expect(
            session.question,
            checkpoint.isOdd
                ? HiLoQuestion.runningCount
                : HiLoQuestion.trueCount);
        final answer = checkpoint.isOdd
            ? running
            : (running / (deck.remaining / 52)).round();
        session.submit(answer);
        expect(session.outcome, HiLoOutcome.correct);
        expect(session.answer, answer);
        expect(session.runningCount, running);
        session.continueAfterReview();
      }
      expect(session.phase, HiLoPhase.complete);
      expect(session.stars, 3);
    });
  }

  test('deadline rejects late submissions and review can end an empty run', () {
    var now = DateTime.utc(2026);
    final session = HiLoSession(HiLoStage.oneDeck, seed: 8, clock: () => now);
    for (var i = 0; i <= session.stage.cardsPerCheckpoint; i++) {
      session.deal();
    }
    expect(session.timeRemaining, const Duration(seconds: 15));
    now = now.add(const Duration(seconds: 14));
    expect(session.expireQuestion(), isFalse);
    now = now.add(const Duration(seconds: 1));
    session.submit(0);
    expect(session.outcome, HiLoOutcome.timedOut);
    expect(session.expireQuestion(), isFalse);
    session.continueAfterReview(outOfHearts: true);
    expect(session.stars, 1);
  });
}
