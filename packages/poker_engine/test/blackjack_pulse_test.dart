import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void _play(BlackjackSession game) {
  game.startHand(1000);
  if (game.phase == BlackjackPhase.player) game.act(BlackjackAction.stand);
  while (game.phase == BlackjackPhase.dealer) {
    game.advanceDealer();
  }
}

void main() {
  test('four-deck shoe uses the 156-card cut and resets on the next hand', () {
    final shoe = BlackjackShoe(deckCount: 4, seed: 85);
    final game = BlackjackSession(shoe: shoe, startingBankroll: 1000000);
    expect(shoe.remaining, 208);
    while (shoe.dealtCards < 156) {
      expect(game.willShuffle, isFalse);
      _play(game);
      expect(shoe.shoeNumber, 1);
    }
    expect(shoe.discardedCards, shoe.dealtCards);
    expect(game.willShuffle, isTrue);
    game.startHand(1000);
    expect(shoe.shoeNumber, 2);
    expect(shoe.discardedCards, 0);
    expect(shoe.remaining, 204);
  });

  for (final decks in [1, 4]) {
    test('$decks-deck cadence, frozen snapshots and feasible choices', () {
      final game =
          BlackjackSession(shoe: BlackjackShoe(deckCount: decks, seed: 29));
      final pulses = BlackjackPulseSession(seed: 14);
      final replay = BlackjackPulseSession(seed: 14);
      final kinds = <BlackjackPulseKind>{};
      var hands = 0;
      for (var i = 0; i < 100; i++) {
        _play(game);
        hands++;
        final pulse = pulses.handCompleted(game.shoe);
        final copy = replay.handCompleted(game.shoe);
        expect(copy?.choices, pulse?.choices);
        if (pulse == null) continue;
        expect(hands, inInclusiveRange(2, 4));
        hands = 0;
        kinds.add(pulse.kind);
        final shoe = game.shoe;
        final expected = switch (pulse.kind) {
          BlackjackPulseKind.acesPlayed => shoe.acesExposed,
          BlackjackPulseKind.tensPlayed => shoe.tenValuesExposed,
          BlackjackPulseKind.tensLeft => decks * 16 - shoe.tenValuesExposed,
          BlackjackPulseKind.running => shoe.runningCount,
          BlackjackPulseKind.trueCount => shoe.trueCount.round(),
          BlackjackPulseKind.bustChance ||
          BlackjackPulseKind.tenChance ||
          BlackjackPulseKind.betSize =>
            throw StateError('Unexpected mid-hand question'),
        };
        expect(pulse.answer, expected);
        expect(pulse.choices.map((n) => n > 0 ? '+$n' : '$n').toSet(),
            hasLength(4));
        expect(pulse.choices, contains(expected));
        expect(pulse.choices.every((n) => (n - expected).abs() <= 3), isTrue);
        final left = shoe.remaining;
        final acesLeft = decks * 4 - shoe.acesExposed;
        _play(game);
        expect(pulse.remainingCards, left);
        expect(pulse.acesLeft, acesLeft);
        expect(pulse.answer, expected);
        expect(() => pulse.choices.add(999), throwsUnsupportedError);
        pulses.answer(expected, Duration.zero);
        replay.answer(expected, Duration.zero);
      }
      expect(
          kinds,
          decks == 1
              ? {
                  BlackjackPulseKind.acesPlayed,
                  BlackjackPulseKind.tensPlayed,
                  BlackjackPulseKind.tensLeft,
                  BlackjackPulseKind.running,
                }
              : {BlackjackPulseKind.running, BlackjackPulseKind.trueCount});
    });
  }

  test('speed threshold, streak multiplier, and bonus separate from settlement',
      () {
    final game = BlackjackSession(shoe: BlackjackShoe(seed: 3));
    final pulses = BlackjackPulseSession(seed: 4);
    BlackjackPulse next() {
      while (true) {
        _play(game);
        final quiz = pulses.handCompleted(game.shoe);
        if (quiz != null) return quiz;
      }
    }

    for (var streak = 1; streak <= 3; streak++) {
      final pulse = next();
      final elapsed = streak == 2
          ? const Duration(seconds: 6, milliseconds: 1)
          : const Duration(seconds: 6);
      final reward = pulses.answer(pulse.answer, elapsed);
      expect(reward.streak, streak);
      expect(reward.speedBonus, streak == 2 ? 0 : 100);
      expect(reward.chips, [200, 100, 300][streak - 1]);
      final before = game.bankroll;
      final net = game.net;
      game.creditTrainingBonus(reward.chips);
      expect(game.bankroll, before + reward.chips);
      expect(game.net, net);
    }
    final pulse = next();
    final reward = pulses.answer(
        pulse.choices.firstWhere((n) => n != pulse.answer), Duration.zero);
    expect(reward,
        (correct: false, streak: 0, multiplier: 1, speedBonus: 0, chips: 0));
    expect(() => pulses.answer(pulse.answer, Duration.zero), throwsStateError);
  });
}
