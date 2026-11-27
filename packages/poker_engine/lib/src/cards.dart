import 'dart:math';

enum Suit { spades, hearts, diamonds, clubs }

enum Rank {
  two('2'),
  three('3'),
  four('4'),
  five('5'),
  six('6'),
  seven('7'),
  eight('8'),
  nine('9'),
  ten('T'),
  jack('J'),
  queen('Q'),
  king('K'),
  ace('A');

  const Rank(this.symbol);
  final String symbol;
  int get value => index + 2;
  int get hiLoValue => value <= 6 ? 1 : (value >= 10 ? -1 : 0);
}

final class Card {
  const Card(this.suit, this.rank);

  factory Card.fromId(int id) {
    RangeError.checkValidIndex(id, standardDeck, 'id');
    return standardDeck[id];
  }

  final Suit suit;
  final Rank rank;
  int get id => suit.index * 13 + rank.index;
  int get hiLoValue => rank.hiLoValue;

  static final List<Card> standardDeck = List.unmodifiable([
    for (final suit in Suit.values)
      for (final rank in Rank.values) Card(suit, rank),
  ]);

  @override
  bool operator ==(Object other) => other is Card && id == other.id;
  @override
  int get hashCode => id;
}

enum CountingStage {
  mini,
  half,
  full;

  List<Card> get cards => List.unmodifiable(Card.standardDeck.where(
        (card) => switch (this) {
          mini => card.suit == Suit.spades &&
              (card.rank.value <= 10 || card.rank == Rank.ace),
          half => card.suit.index < 2,
          full => true,
        },
      ));
}

final class DeckManager {
  DeckManager({this.deckCount = 1, int? seed})
      : _cards = ([
          for (var i = 0; i < _checkedDeckCount(deckCount); i++)
            ...Card.standardDeck
        ]..shuffle(Random(seed)));

  DeckManager.forStage(CountingStage stage, {int? seed})
      : deckCount = 1,
        _cards = (stage.cards.toList()..shuffle(Random(seed)));

  final int deckCount;
  final List<Card> _cards;
  final List<Card> _consumed = [];
  int _runningCount = 0;
  List<Card> get activeCards => List.unmodifiable(_cards);
  List<Card> get burnedOrDealtCards => List.unmodifiable(_consumed);
  int get remaining => _cards.length;
  int get runningCount => _runningCount;
  double get trueCount => remaining == 0 ? 0 : runningCount * 52 / remaining;

  Card deal() {
    if (_cards.isEmpty) throw StateError('The deck is empty.');
    final card = _cards.removeLast();
    _consumed.add(card);
    _runningCount += card.hiLoValue;
    return card;
  }

  Card burn() => deal();

  static int _checkedDeckCount(int count) => RangeError.checkValueInInterval(
        count,
        1,
        4,
        'deckCount',
      );
}
