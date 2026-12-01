import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void _play(BlackjackSession game) {
  game.startHand(highRollerUnit);
  if (game.phase == BlackjackPhase.player) game.act(BlackjackAction.stand);
  while (game.phase == BlackjackPhase.dealer) {
    game.advanceDealer();
  }
}

void main() {
  test('unrounded thresholds, warning, affordable fallback and bonus', () {
    for (final (count, units) in [
      (-2.0, 1),
      (0.0, 1),
      (1.0, 1),
      (1.999, 1),
      (2.0, 2),
      (2.999, 2),
      (3.0, 4),
      (3.999, 4),
      (4.0, 8),
      (20.0, 8),
    ]) {
      expect(highRollerRamp(count), units);
    }
    HighRollerBetGrade grade(int wager, double count,
            {int bankroll = 100000}) =>
        gradeHighRollerBet(
            wager: wager,
            bankroll: bankroll,
            trueCount: count,
            correctCountReward: 200);
    expect(grade(2000, 0), (correct: false, badBet: true, bonus: 0));
    expect(grade(2000, -0.01).badBet, isTrue);
    expect(grade(2000, 0.01), (correct: false, badBet: false, bonus: 0));
    expect(grade(4000, 3), (correct: true, badBet: false, bonus: 200));
    expect(grade(4000, 4, bankroll: 7900),
        (correct: true, badBet: false, bonus: 200));
    expect(grade(1000, 4, bankroll: 999).correct, isFalse);
    expect(
        gradeHighRollerBet(wager: 1000, bankroll: 1000, trueCount: 0).bonus, 0);
  });

  test('four-deck ramp reads zero before a new shoe and restores zero balance',
      () {
    final game = BlackjackSession(shoe: BlackjackShoe(deckCount: 4, seed: 47));
    while (!game.willShuffle) {
      _play(game);
    }
    expect(highRollerWagerCount(game), 0);
    expect(game.shoe.trueCount, isNot(0));
    final restored = BlackjackSession(startingBankroll: 0);
    expect(restored.bankroll, 0);
    expect(() => restored.startHand(highRollerUnit), throwsArgumentError);
  });

  test('count and four-choice sizing alternate; no pre-bet pulse on a bust-out',
      () {
    final game = BlackjackSession(shoe: BlackjackShoe(deckCount: 4, seed: 15));
    final pulses = BlackjackPulseSession(seed: 10);
    BlackjackPulse next() {
      for (var i = 0; i < 4; i++) {
        _play(game);
        final quiz = pulses.bankrollHandCompleted(game);
        if (quiz != null) return quiz;
      }
      throw StateError('Missing pulse');
    }

    final count = next();
    expect(count.kind, BlackjackPulseKind.trueCount);
    expect(count.answer, game.shoe.trueCount.round());
    final reward = pulses.answer(count.answer, Duration.zero);
    expect(reward.chips, 200);
    final sizing = next();
    expect(sizing.kind, BlackjackPulseKind.betSize);
    expect(sizing.choices, [1, 2, 4, 8]);
    expect(sizing.answer, highRollerRamp(sizing.scenarioCount!.toDouble()));
    expect(pulses.answer(sizing.answer, Duration.zero).correct, isTrue);
    final busted = BlackjackSession(startingBankroll: 999);
    for (var i = 0; i < 5; i++) {
      expect(pulses.bankrollHandCompleted(busted), isNull);
    }
  });
}
