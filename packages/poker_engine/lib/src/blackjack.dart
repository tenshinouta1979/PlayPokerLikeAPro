import 'dart:math';

import 'cards.dart';

enum BlackjackPhase { ready, player, dealer, settled }

enum BlackjackAction { hit, stand, doubleDown, split }

enum BlackjackOutcome { blackjack, win, push, loss, bust, voided }

typedef BlackjackResult = ({BlackjackOutcome outcome, int wager, int paid});

typedef BlackjackValue = ({int total, bool soft});

int blackjackRankValue(Rank rank) =>
    rank == Rank.ace ? 11 : min(rank.value, 10);

BlackjackValue blackjackValue(Iterable<Card> cards) {
  var total = 0;
  var hasAce = false;
  for (final card in cards) {
    if (card.rank == Rank.ace) {
      total++;
      hasAce = true;
    } else {
      total += blackjackRankValue(card.rank);
    }
  }
  final soft = hasAce && total + 10 <= 21;
  return (total: total + (soft ? 10 : 0), soft: soft);
}

final class BlackjackShoe {
  BlackjackShoe(
      {this.deckCount = 1,
      int? seed,
      this.penetration = 75,
      Iterable<Card> openingCards = const []})
      : _random = Random(seed) {
    RangeError.checkValueInInterval(deckCount, 1, 4, 'deckCount');
    RangeError.checkValueInInterval(penetration, 1, 90, 'penetration');
    _shuffle(openingCards);
  }

  final int deckCount;
  final int penetration;
  final Random _random;
  final _remaining = <Card>[];
  final _exposed = <Card>[];
  final _discarded = <Card>[];
  int _shoeNumber = 0;
  int _acesExposed = 0;
  int _tenValuesExposed = 0;
  int _runningCount = 0;

  int get shoeNumber => _shoeNumber;
  int get remaining => _remaining.length;
  int get dealtCards => deckCount * 52 - remaining;
  List<Card> get exposedCards => List.unmodifiable(_exposed);
  List<Card> get discardPile => List.unmodifiable(_discarded);
  int get discardedCards => _discarded.length;
  int get acesExposed => _acesExposed;
  int get tenValuesExposed => _tenValuesExposed;
  int get runningCount => _runningCount;
  double get remainingDecks => remaining / 52;
  double get trueCount => remaining == 0 ? 0 : runningCount / remainingDecks;
  bool get cutCardReached => dealtCards * 100 >= deckCount * 52 * penetration;

  void _shuffle([Iterable<Card> openingCards = const []]) {
    final opening = openingCards.toList();
    final cards = [
      for (var i = 0; i < deckCount; i++) ...Card.standardDeck,
    ];
    for (final card in opening) {
      if (!cards.remove(card)) {
        throw ArgumentError('Opening cards exceed available copies.');
      }
    }
    cards.shuffle(_random);
    _remaining
      ..clear()
      ..addAll(cards)
      ..addAll(opening.reversed);
    _shoeNumber++;
    _discarded.clear();
    _exposed.clear();
    _acesExposed = 0;
    _tenValuesExposed = 0;
    _runningCount = 0;
  }

  void _expose(Card card) {
    _exposed.add(card);
    if (card.rank == Rank.ace) _acesExposed++;
    if (card.rank != Rank.ace && card.rank.value >= 10) _tenValuesExposed++;
    _runningCount += card.hiLoValue;
  }

  Card _draw({bool exposed = true}) {
    final card = _remaining.removeLast();
    if (exposed) _expose(card);
    return card;
  }
}

final class _Hand {
  _Hand(this.cards, this.wager);
  final List<Card> cards;
  int wager;
  int get total => blackjackValue(cards).total;
}

final class BlackjackSession {
  BlackjackSession({BlackjackShoe? shoe, this.startingBankroll = 100000})
      : shoe = shoe ?? BlackjackShoe(),
        _bankroll = startingBankroll {
    if (startingBankroll < 0) {
      throw ArgumentError.value(startingBankroll, 'startingBankroll');
    }
  }

  final BlackjackShoe shoe;
  final int startingBankroll;
  int _bankroll;
  int _active = 0;
  final _hands = <_Hand>[];
  final _dealer = <Card>[];
  bool _holeRevealed = false;
  BlackjackPhase _phase = BlackjackPhase.ready;
  List<BlackjackResult> _results = const [];

  BlackjackPhase get phase => _phase;
  int get bankroll => _bankroll;
  int get activeHand => _active;
  bool get canBet =>
      phase == BlackjackPhase.ready || phase == BlackjackPhase.settled;
  bool get willShuffle => canBet && shoe.cutCardReached;
  List<List<Card>> get playerHands => List.unmodifiable(
      _hands.map((hand) => List<Card>.unmodifiable(hand.cards)));
  List<Card?> get dealerCards => List.unmodifiable([
        for (var i = 0; i < _dealer.length; i++)
          i == 1 && !_holeRevealed ? null : _dealer[i],
      ]);
  List<BlackjackResult> get results => _results;
  int get net => results.fold(0, (sum, line) => sum + line.paid - line.wager);

  void creditTrainingBonus(int cents) {
    if (!canBet) throw StateError('Training bonuses are paid between hands.');
    RangeError.checkNotNegative(cents, 'cents');
    _bankroll += cents;
  }

  Set<BlackjackAction> get legalActions {
    if (phase != BlackjackPhase.player) return const {};
    final hand = _hands[_active];
    return {
      BlackjackAction.hit,
      BlackjackAction.stand,
      if (hand.cards.length == 2 && bankroll >= hand.wager)
        BlackjackAction.doubleDown,
      if (_hands.length == 1 &&
          hand.cards.length == 2 &&
          hand.cards.first.rank == hand.cards.last.rank &&
          bankroll >= hand.wager)
        BlackjackAction.split,
    };
  }

  void startHand(int wager) {
    if (!canBet) throw StateError('A hand is already in progress.');
    if (wager <= 0 || wager.isOdd || wager > bankroll) {
      throw ArgumentError.value(
          wager, 'wager', 'Must fund an even number of cents.');
    }
    if (willShuffle) shoe._shuffle();
    _bankroll -= wager;
    _hands
      ..clear()
      ..add(_Hand([shoe._draw()], wager));
    _dealer
      ..clear()
      ..add(shoe._draw());
    _hands.single.cards.add(shoe._draw());
    _dealer.add(shoe._draw(exposed: false));
    _active = 0;
    _holeRevealed = false;
    _results = const [];
    _phase = _playerNatural || _dealerNatural
        ? BlackjackPhase.dealer
        : BlackjackPhase.player;
  }

  bool get _playerNatural =>
      _hands.length == 1 &&
      _hands.single.cards.length == 2 &&
      _hands.single.total == 21;
  bool get _dealerNatural =>
      _dealer.length == 2 && blackjackValue(_dealer).total == 21;

  void act(BlackjackAction action) {
    if (!legalActions.contains(action))
      throw StateError('Illegal action: $action.');
    final hand = _hands[_active];
    switch (action) {
      case BlackjackAction.hit:
        if (!_canDraw(1)) return;
        hand.cards.add(shoe._draw());
        if (hand.total >= 21) _finishPlayerHand();
      case BlackjackAction.stand:
        _finishPlayerHand();
      case BlackjackAction.doubleDown:
        if (!_canDraw(1)) return;
        _bankroll -= hand.wager;
        hand.wager *= 2;
        hand.cards.add(shoe._draw());
        _finishPlayerHand();
      case BlackjackAction.split:
        if (!_canDraw(2)) return;
        _bankroll -= hand.wager;
        final second = hand.cards.removeLast();
        hand.cards.add(shoe._draw());
        _hands.add(_Hand([second, shoe._draw()], hand.wager));
        if (second.rank == Rank.ace) {
          _phase = BlackjackPhase.dealer;
        } else if (hand.total == 21) {
          _finishPlayerHand();
        }
    }
  }

  void _finishPlayerHand() {
    while (++_active < _hands.length) {
      if (_hands[_active].total < 21) return;
    }
    _phase = BlackjackPhase.dealer;
  }

  void _revealHole() {
    if (_holeRevealed) return;
    _holeRevealed = true;
    shoe._expose(_dealer[1]);
  }

  void advanceDealer() {
    if (phase != BlackjackPhase.dealer)
      throw StateError('Not the dealer turn.');
    if (!_holeRevealed) {
      _revealHole();
    } else if (!_playerNatural &&
        _hands.any((hand) => hand.total <= 21) &&
        blackjackValue(_dealer).total < 17) {
      if (!_canDraw(1)) return;
      _dealer.add(shoe._draw());
    }
    if (_playerNatural ||
        _hands.every((hand) => hand.total > 21) ||
        blackjackValue(_dealer).total >= 17) {
      _settle();
    }
  }

  bool _canDraw(int count) {
    if (shoe.remaining >= count) return true;
    _revealHole();
    _settle(voided: true);
    return false;
  }

  void _settle({bool voided = false}) {
    final dealer = blackjackValue(_dealer).total;
    _results = List.unmodifiable([
      for (final hand in _hands)
        _payment(
            hand.wager,
            voided
                ? BlackjackOutcome.voided
                : switch (hand.total) {
                    > 21 => BlackjackOutcome.bust,
                    _ when _playerNatural && _dealerNatural =>
                      BlackjackOutcome.push,
                    _ when _playerNatural => BlackjackOutcome.blackjack,
                    _ when _dealerNatural => BlackjackOutcome.loss,
                    _ when dealer > 21 || hand.total > dealer =>
                      BlackjackOutcome.win,
                    _ when hand.total == dealer => BlackjackOutcome.push,
                    _ => BlackjackOutcome.loss,
                  }),
    ]);
    for (final line in results) {
      _bankroll += line.paid;
    }
    shoe._discarded.addAll(_dealer);
    for (final hand in _hands) {
      shoe._discarded.addAll(hand.cards);
    }
    _phase = BlackjackPhase.settled;
  }

  BlackjackResult _payment(int wager, BlackjackOutcome outcome) => (
        outcome: outcome,
        wager: wager,
        paid: switch (outcome) {
          BlackjackOutcome.blackjack => wager * 5 ~/ 2,
          BlackjackOutcome.win => wager * 2,
          BlackjackOutcome.push || BlackjackOutcome.voided => wager,
          BlackjackOutcome.loss || BlackjackOutcome.bust => 0,
        },
      );
}
