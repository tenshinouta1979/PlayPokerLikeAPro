import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

List<Card> _cards(List<Rank> ranks) => [
      for (var i = 0; i < ranks.length; i++) Card(Suit.values[i % 4], ranks[i]),
    ];

BlackjackSession _game(List<Rank> ranks) =>
    BlackjackSession(shoe: BlackjackShoe(seed: 21, openingCards: _cards(ranks)))
      ..startHand(1000);

void main() {
  test('ten up: no-ace peek affects exact odds, but actual hole does not', () {
    for (final hole in [Rank.two, Rank.king]) {
      final game = _game([Rank.nine, Rank.ten, Rank.seven, hole]);
      expect(game.dealerCards.last, isNull);
      expect(blackjackNextCardOdds(game), (
        bust: 29 * 44,
        tenValue: 15 * 44,
        total: 45 * 48,
      ));
    }
    final dealerNatural = _game([Rank.nine, Rank.ten, Rank.seven, Rank.ace]);
    expect(blackjackNextCardOdds(dealerNatural), isNull);
  });

  test('ace up: tens are excluded from the hole, not from the next draw', () {
    final game = _game([Rank.nine, Rank.ace, Rank.seven, Rank.two]);
    expect(blackjackNextCardOdds(game), (
      bust: 14 * 32 + 16 * 33,
      tenValue: 16 * 33,
      total: 33 * 48,
    ));
  });

  test('soft 17 cannot bust; a visible hit updates the next-draw odds', () {
    final game = _game([Rank.ace, Rank.nine, Rank.six, Rank.two, Rank.king]);
    expect(blackjackNextCardOdds(game), (
      bust: 0,
      tenValue: 16 * 48,
      total: 49 * 48,
    ));
    game.act(BlackjackAction.hit);
    expect(blackjackNextCardOdds(game), (
      bust: 33 * 47,
      tenValue: 15 * 47,
      total: 48 * 47,
    ));
  });

  test('odds pulse is seeded, frozen, spaced and does not act', () {
    final game = _game([Rank.nine, Rank.ten, Rank.seven, Rank.two, Rank.three]);
    final pulses = BlackjackPulseSession(seed: 8);
    final replay = BlackjackPulseSession(seed: 8);
    BlackjackPulse? pulse;
    var decision = 0;
    while (pulse == null && decision < 4) {
      decision++;
      pulse = pulses.firstPlayerDecision(game);
      expect(replay.firstPlayerDecision(game)?.choices, pulse?.choices);
    }
    final quiz = pulse!;
    expect(decision, inInclusiveRange(2, 4));
    expect(quiz.answer, quiz.kind == BlackjackPulseKind.bustChance ? 59 : 31);
    expect(quiz.playerTotal, 16);
    final choices = quiz.choices.toList()..sort();
    expect(choices.toSet(), hasLength(4));
    for (var i = 1; i < choices.length; i++) {
      expect(choices[i] - choices[i - 1], greaterThanOrEqualTo(5));
    }
    final before = game.playerHands;
    pulses.answer(quiz.answer, Duration.zero);
    expect(game.playerHands, before);
    expect(game.phase, BlackjackPhase.player);
    game.act(BlackjackAction.hit);
    expect(quiz.playerTotal, 16);
  });

  test(
      'all six index plays are inclusive, use raw TC, and require legal actions',
      () {
    const hit = BlackjackAction.hit;
    const stand = BlackjackAction.stand;
    const doubleDown = BlackjackAction.doubleDown;
    for (final (ranks, up, threshold, action) in [
      ([Rank.nine, Rank.seven], Rank.king, 0, stand),
      ([Rank.nine, Rank.six], Rank.ten, 4, stand),
      ([Rank.nine, Rank.three], Rank.three, 2, stand),
      ([Rank.nine, Rank.three], Rank.two, 3, stand),
      ([Rank.six, Rank.four], Rank.queen, 4, doubleDown),
      ([Rank.six, Rank.five], Rank.ace, 1, doubleDown),
    ]) {
      BlackjackStrategy at(double count,
              [Set<BlackjackAction> legal = const {hit, stand, doubleDown}]) =>
          blackjackStrategy(
              hand: _cards(ranks),
              dealerUp: up,
              legal: legal,
              trueCount: count);
      expect(at(threshold - .001),
          (basic: hit, recommended: hit, deviationThreshold: null));
      expect(at(threshold.toDouble()),
          (basic: hit, recommended: action, deviationThreshold: threshold));
      expect(at(threshold + .001).recommended, action);
      if (action == doubleDown) expect(at(99, {hit, stand}).recommended, hit);
    }
  });

  test('S17 basic strategy covers hard, soft, pair and double fallback', () {
    BlackjackAction basic(List<Rank> ranks, Rank up,
            [Set<BlackjackAction> legal = const {
              BlackjackAction.hit,
              BlackjackAction.stand,
              BlackjackAction.doubleDown,
              BlackjackAction.split,
            }]) =>
        blackjackStrategy(
                hand: _cards(ranks), dealerUp: up, legal: legal, trueCount: 0)
            .recommended;
    expect(basic([Rank.eight, Rank.eight], Rank.ten), BlackjackAction.split);
    expect(basic([Rank.ten, Rank.six], Rank.six), BlackjackAction.stand);
    expect(basic([Rank.ace, Rank.seven], Rank.six), BlackjackAction.doubleDown);
    expect(basic([Rank.ace, Rank.seven], Rank.two), BlackjackAction.stand);
    expect(basic([Rank.ace, Rank.seven], Rank.nine), BlackjackAction.hit);
    expect(
        basic([Rank.ace, Rank.seven], Rank.six,
            {BlackjackAction.hit, BlackjackAction.stand}),
        BlackjackAction.stand);
    expect(
        basic([Rank.six, Rank.five], Rank.eight,
            {BlackjackAction.hit, BlackjackAction.stand}),
        BlackjackAction.hit);
  });
}
