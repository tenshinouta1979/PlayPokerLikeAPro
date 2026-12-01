import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

List<Card> _opening(List<Rank> ranks) {
  final seen = <Rank, int>{};
  return [
    for (final rank in ranks)
      Card(
          Suit.values[
              seen.update(rank, (count) => count + 1, ifAbsent: () => 0)],
          rank),
  ];
}

BlackjackSession _game(List<Rank> ranks, {int balance = 100000}) =>
    BlackjackSession(
      shoe: BlackjackShoe(seed: 12, openingCards: _opening(ranks)),
      startingBankroll: balance,
    );

void _dealer(BlackjackSession game) {
  while (game.phase == BlackjackPhase.dealer) {
    game.advanceDealer();
  }
}

void main() {
  test('aces soften and revalue, and other face cards are worth ten', () {
    expect(blackjackValue(_opening([Rank.ace, Rank.ace, Rank.five])),
        (total: 17, soft: true));
    expect(blackjackValue(_opening([Rank.ace, Rank.ace, Rank.five, Rank.king])),
        (total: 17, soft: false));
    expect(blackjackValue(_opening([Rank.jack, Rank.queen, Rank.two])),
        (total: 22, soft: false));
  });

  test('seeded shoes deal identically; the hole card is counted on reveal only',
      () {
    final seeded = [
      for (var i = 0; i < 2; i++)
        BlackjackSession(shoe: BlackjackShoe(seed: 91))..startHand(1000),
    ];
    expect(seeded.first.playerHands, seeded.last.playerHands);
    expect(seeded.first.dealerCards, seeded.last.dealerCards);

    final game = _game([Rank.two, Rank.ace, Rank.king, Rank.six]);
    game.startHand(1000);
    final shoe = game.shoe;
    expect(game.dealerCards.last, isNull);
    expect(shoe.dealtCards, 4);
    expect(shoe.acesExposed, 1);
    expect(shoe.tenValuesExposed, 1);
    expect(shoe.runningCount, -1);
    expect(shoe.exposedCards.map((card) => card.rank),
        [Rank.two, Rank.ace, Rank.king]);
    expect(shoe.remainingDecks, 48 / 52);
    expect(shoe.trueCount, -1 / (48 / 52));
    expect(shoe.discardedCards, 0);
    game.act(BlackjackAction.stand);
    _dealer(game);
    expect(shoe.runningCount, 0);
    expect(shoe.discardedCards, 4);
    expect(shoe.discardPile, unorderedEquals(shoe.exposedCards));
    expect(game.dealerCards.last!.rank, Rank.six);
    expect(game.results.single.outcome, BlackjackOutcome.loss);
  });

  test(
      'naturals pay 3:2 or push with dealer blackjack; dealer blackjack preempts actions',
      () {
    for (final (ranks, outcome, paid) in [
      (
        [Rank.ace, Rank.five, Rank.king, Rank.six],
        BlackjackOutcome.blackjack,
        2500
      ),
      ([Rank.ace, Rank.ten, Rank.king, Rank.ace], BlackjackOutcome.push, 1000),
      ([Rank.nine, Rank.ten, Rank.king, Rank.ace], BlackjackOutcome.loss, 0),
    ]) {
      final game = _game(ranks)..startHand(1000);
      expect(game.legalActions, isEmpty);
      expect(game.dealerCards.last, isNull);
      _dealer(game);
      expect(game.results.single, (outcome: outcome, wager: 1000, paid: paid));
      expect(game.bankroll, 99000 + paid);
    }
  });

  test('non-ace split supports double, tracks both wagers, and cannot resplit',
      () {
    final game = _game([
      Rank.eight,
      Rank.ten,
      Rank.eight,
      Rank.seven,
      Rank.three,
      Rank.eight,
      Rank.king,
      Rank.two,
      Rank.king,
    ])
      ..startHand(1000);
    game.act(BlackjackAction.split);
    expect(
        game.playerHands.map((hand) => blackjackValue(hand).total), [11, 16]);
    game.act(BlackjackAction.doubleDown);
    expect(game.activeHand, 1);
    expect(game.bankroll, 97000);
    expect(game.legalActions, isNot(contains(BlackjackAction.split)));
    game.act(BlackjackAction.hit);
    expect(game.legalActions, isNot(contains(BlackjackAction.doubleDown)));
    game.act(BlackjackAction.hit);
    _dealer(game);
    expect(game.results, [
      (outcome: BlackjackOutcome.win, wager: 2000, paid: 4000),
      (outcome: BlackjackOutcome.bust, wager: 1000, paid: 0),
    ]);
    expect(game.net, 1000);
    expect(game.bankroll, 101000);
  });

  test('dealer stands on soft 17 without drawing', () {
    final game = _game([Rank.ten, Rank.ace, Rank.eight, Rank.six, Rank.four])
      ..startHand(1000);
    game.act(BlackjackAction.stand);
    _dealer(game);
    expect(blackjackValue(game.dealerCards.whereType<Card>()),
        (total: 17, soft: true));
    expect(game.shoe.dealtCards, 4);
    expect(game.results.single.outcome, BlackjackOutcome.win);
  });

  test('split aces receive one card each and split 21 pays 1:1', () {
    final game = _game([
      Rank.ace,
      Rank.ten,
      Rank.ace,
      Rank.nine,
      Rank.queen,
      Rank.eight,
    ])
      ..startHand(1000);
    game.act(BlackjackAction.split);
    expect(game.phase, BlackjackPhase.dealer);
    expect(game.legalActions, isEmpty);
    _dealer(game);
    expect(game.results, [
      (outcome: BlackjackOutcome.win, wager: 1000, paid: 2000),
      (outcome: BlackjackOutcome.push, wager: 1000, paid: 1000),
    ]);
  });

  test('double takes one card, busts and loses the doubled stake', () {
    final game = _game([Rank.ten, Rank.six, Rank.two, Rank.ace, Rank.king])
      ..startHand(1000);
    game.act(BlackjackAction.doubleDown);
    expect(game.playerHands.single, hasLength(3));
    _dealer(game);
    expect(game.results.single,
        (outcome: BlackjackOutcome.bust, wager: 2000, paid: 0));
    expect(game.shoe.discardedCards, 5);
  });

  test('split requires matching ranks and extra bets need available funds', () {
    final game =
        _game([Rank.ten, Rank.two, Rank.king, Rank.seven], balance: 1000);
    expect(() => game.startHand(999), throwsArgumentError);
    game.startHand(1000);
    expect(game.legalActions, {BlackjackAction.hit, BlackjackAction.stand});
    expect(() => game.act(BlackjackAction.doubleDown), throwsStateError);
    expect(() => game.startHand(1000), throwsStateError);
    final mixed = _game([Rank.ten, Rank.two, Rank.king, Rank.seven])
      ..startHand(1000);
    expect(mixed.legalActions, isNot(contains(BlackjackAction.split)));
  });

  test(
      'cut card waits until the hand ends; exhaustion voids and resets next hand',
      () {
    final tail = _opening([
      Rank.two,
      Rank.ace,
      Rank.two,
      Rank.ace,
      Rank.ace,
      Rank.ace,
      Rank.two,
      Rank.three,
      Rank.four,
      Rank.three,
      Rank.three,
      Rank.four,
      Rank.four,
      Rank.four,
    ]);
    final reserve = Card.standardDeck
        .where((card) => !tail.contains(card))
        .toList()
      ..sort((a, b) => b.rank.value.compareTo(a.rank.value));
    final dealerCards = reserve.take(18).toList();
    final playerCards = reserve.skip(18).toList();
    final shoe = BlackjackShoe(seed: 12, openingCards: [
      for (var i = 0; i < 9; i++) ...[
        playerCards[i == 0 ? 16 : (i - 1) * 2],
        dealerCards[i * 2],
        playerCards[i == 0 ? 17 : (i - 1) * 2 + 1],
        dealerCards[i * 2 + 1],
        if (i == 0) ...playerCards.skip(18),
      ],
      ...tail,
    ]);
    final game = BlackjackSession(shoe: shoe);
    for (var i = 0; i < 9; i++) {
      game.startHand(1000);
      if (i == 0) {
        game.act(BlackjackAction.hit);
        game.act(BlackjackAction.hit);
      }
      game.act(BlackjackAction.stand);
      _dealer(game);
    }
    expect(shoe.dealtCards, 38);
    final bankroll = game.bankroll;
    game.startHand(1000);
    expect(shoe.cutCardReached, isTrue);
    expect(game.willShuffle, isFalse);
    game.act(BlackjackAction.split);
    for (var hand = 0; hand < 2; hand++) {
      for (var i = 0; i < 4; i++) {
        game.act(BlackjackAction.hit);
      }
      if (hand == 0) game.act(BlackjackAction.stand);
    }
    expect(shoe.remaining, 0);
    game.act(BlackjackAction.hit);
    expect(game.results.map((line) => line.outcome),
        [BlackjackOutcome.voided, BlackjackOutcome.voided]);
    expect(game.bankroll, bankroll);
    expect(shoe.discardedCards, 52);
    expect(shoe.shoeNumber, 1);
    expect(game.willShuffle, isTrue);
    game.startHand(1000);
    expect(shoe.shoeNumber, 2);
    expect(shoe.remaining, 48);
    expect(shoe.discardedCards, 0);
    expect(shoe.exposedCards, hasLength(3));
    expect(shoe.acesExposed, lessThanOrEqualTo(3));
  });
}
