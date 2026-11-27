import 'cards.dart';

enum HandCategory {
  highCard,
  pair,
  twoPair,
  threeOfAKind,
  straight,
  flush,
  fullHouse,
  fourOfAKind,
  straightFlush,
}

final class HandRank implements Comparable<HandRank> {
  const HandRank._(this.value);
  final int value;
  HandCategory get category => HandCategory.values[value >> 20];

  @override
  int compareTo(HandRank other) => value.compareTo(other.value);
  @override
  bool operator ==(Object other) => other is HandRank && value == other.value;
  @override
  int get hashCode => value;
}

abstract final class HandEvaluator {
  static HandRank evaluate(Iterable<Card> cards) {
    final hand = cards.toList();
    RangeError.checkValueInInterval(hand.length, 5, 7, 'cards.length');
    if (hand.toSet().length != hand.length) {
      throw ArgumentError('A hand cannot contain duplicate cards.');
    }
    return HandRank._(_value(hand, const []));
  }

  // Inputs are already validated and disjoint in simulation loops.
  static int _value(List<Card> first, List<Card> second) {
    final counts = List<int>.filled(15, 0);
    final suitMasks = List<int>.filled(4, 0);
    final suitCounts = List<int>.filled(4, 0);
    var mask = 0;
    for (final cards in [first, second]) {
      for (final card in cards) {
        final rank = card.rank.value;
        final suit = card.suit.index;
        counts[rank]++;
        suitCounts[suit]++;
        suitMasks[suit] |= 1 << rank;
        mask |= 1 << rank;
      }
    }
    var flushMask = 0;
    for (var suit = 0; suit < 4; suit++) {
      if (suitCounts[suit] >= 5) {
        flushMask = suitMasks[suit];
        final high = _straightHigh(flushMask);
        if (high != 0) return _pack(HandCategory.straightFlush, high);
      }
    }
    var quads = 0, trips = 0, secondTrips = 0, pair = 0, secondPair = 0;
    for (var rank = 14; rank >= 2; rank--) {
      switch (counts[rank]) {
        case 4:
          quads = rank;
        case 3:
          if (trips == 0) {
            trips = rank;
          } else {
            secondTrips = rank;
          }
        case 2:
          if (pair == 0) {
            pair = rank;
          } else if (secondPair == 0) {
            secondPair = rank;
          }
      }
    }
    if (quads != 0) {
      return _pack(HandCategory.fourOfAKind, quads) |
          _top(mask & ~(1 << quads), 1, 12);
    }
    if (trips != 0 && (secondTrips != 0 || pair != 0)) {
      return _pack(HandCategory.fullHouse, trips) |
          ((secondTrips > pair ? secondTrips : pair) << 12);
    }
    if (flushMask != 0) {
      return _pack(HandCategory.flush) | _top(flushMask, 5, 16);
    }
    final straight = _straightHigh(mask);
    if (straight != 0) return _pack(HandCategory.straight, straight);
    if (trips != 0) {
      return _pack(HandCategory.threeOfAKind, trips) |
          _top(mask & ~(1 << trips), 2, 12);
    }
    if (secondPair != 0) {
      return _pack(HandCategory.twoPair, pair) |
          (secondPair << 12) |
          _top(mask & ~(1 << pair) & ~(1 << secondPair), 1, 8);
    }
    if (pair != 0) {
      return _pack(HandCategory.pair, pair) | _top(mask & ~(1 << pair), 3, 12);
    }
    return _top(mask, 5, 16);
  }

  static int _pack(HandCategory category, [int high = 0]) =>
      (category.index << 20) | (high << 16);

  static int _top(int mask, int slots, int shift) {
    var value = 0;
    for (var rank = 14; rank >= 2 && slots > 0; rank--) {
      if ((mask & (1 << rank)) != 0) {
        value |= rank << shift;
        shift -= 4;
        slots--;
      }
    }
    return value;
  }

  static int _straightHigh(int mask) {
    mask |= (mask >> 13) & 2;
    for (var high = 14; high >= 5; high--) {
      if (((mask >> (high - 4)) & 31) == 31) return high;
    }
    return 0;
  }
}

int scoreDisjointHands(List<Card> hand, List<Card> board) =>
    HandEvaluator._value(hand, board);
