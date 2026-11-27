import 'dart:math';

import 'cards.dart';
import 'hand_evaluator.dart';

abstract final class PokerOdds {
  static double potOdds(int pot, int call) {
    RangeError.checkNotNegative(pot, 'pot');
    RangeError.checkNotNegative(call, 'call');
    return call == 0 ? 0 : call / (pot + call);
  }

  static double requiredEquity({required int pot, required int call}) =>
      potOdds(pot, call);

  static double ruleOfTwoAndFour(int outs, {required int cardsToCome}) {
    RangeError.checkValueInInterval(outs, 0, 52, 'outs');
    RangeError.checkValueInInterval(cardsToCome, 1, 2, 'cardsToCome');
    return min(1, outs * cardsToCome * .02);
  }

  static double hitProbability(int outs, int unseen, {int draws = 1}) {
    RangeError.checkValueInInterval(unseen, 0, 52, 'unseen');
    RangeError.checkValueInInterval(outs, 0, unseen, 'outs');
    RangeError.checkValueInInterval(draws, 0, unseen, 'draws');
    var miss = 1.0;
    for (var draw = 0; draw < draws; draw++) {
      if (unseen - outs - draw <= 0) return 1;
      miss *= (unseen - outs - draw) / (unseen - draw);
    }
    return 1 - miss;
  }
}

enum DirtyOutReason { pairedBoard, connectedBoard, opponentAheadOrTied }

final class PokerOut {
  PokerOut._(this.card, Set<DirtyOutReason> reasons)
      : reasons = Set.unmodifiable(reasons);
  final Card card;
  final Set<DirtyOutReason> reasons;
  bool get isDirty => reasons.isNotEmpty;
}

final class OutsResult {
  OutsResult._(List<PokerOut> outs, this.unseen)
      : outs = List.unmodifiable(outs);
  final List<PokerOut> outs;
  final int unseen;
  int get cleanCount => outs.where((out) => !out.isDirty).length;
  double get nextCardHitProbability =>
      PokerOdds.hitProbability(outs.length, unseen);
  double get nextCardCleanHitProbability =>
      PokerOdds.hitProbability(cleanCount, unseen);
}

abstract final class OutsCalculator {
  /// Counts cards that improve the best-hand category, or specifically reach
  /// [targetCategory]. Kicker-only and board-only improvements are not outs.
  static OutsResult calculate({
    required List<Card> hero,
    required List<Card> board,
    List<Card> dead = const [],
    List<List<Card>> opponents = const [],
    HandCategory? targetCategory,
  }) {
    RangeError.checkValueInInterval(board.length, 3, 4, 'board.length');
    final remaining = _remaining(hero, board, dead, opponents);
    if (remaining.isEmpty) throw ArgumentError('No unseen cards remain.');
    final initial = scoreDisjointHands(hero, board) >> 20;
    final outs = <PokerOut>[];
    for (final card in remaining) {
      final next = [...board, card];
      final heroScore = scoreDisjointHands(hero, next);
      final category = heroScore >> 20;
      if (category <= initial ||
          (targetCategory != null && category != targetCategory.index) ||
          (next.length == 5 &&
              heroScore == scoreDisjointHands(const [], next))) {
        continue;
      }
      final rankGroup = switch (HandCategory.values[category]) {
        HandCategory.pair ||
        HandCategory.twoPair ||
        HandCategory.threeOfAKind ||
        HandCategory.fourOfAKind =>
          true,
        _ => false,
      };
      if (rankGroup && !hero.any((hole) => hole.rank == card.rank)) continue;
      final reasons = <DirtyOutReason>{};
      if (opponents.isNotEmpty) {
        if (opponents
            .any((hand) => scoreDisjointHands(hand, next) >= heroScore)) {
          reasons.add(DirtyOutReason.opponentAheadOrTied);
        }
      } else {
        if (category < HandCategory.fullHouse.index &&
            next.map((c) => c.rank).toSet().length < next.length) {
          reasons.add(DirtyOutReason.pairedBoard);
        }
        if (category <= HandCategory.flush.index &&
            _connects(board, next, card)) {
          reasons.add(DirtyOutReason.connectedBoard);
        }
      }
      outs.add(PokerOut._(card, reasons));
    }
    return OutsResult._(outs, remaining.length);
  }

  static bool _connects(List<Card> board, List<Card> next, Card card) {
    if (next.where((c) => c.suit == card.suit).length >= 4) return true;
    if (board.any((c) => c.rank == card.rank)) return false;
    final ranks = next.map((c) => c.rank.value).toSet();
    if (ranks.contains(14)) ranks.add(1);
    for (var high = 5; high <= 14; high++) {
      if ((card.rank.value >= high - 4 && card.rank.value <= high ||
              (card.rank == Rank.ace && high == 5)) &&
          ranks.where((rank) => rank >= high - 4 && rank <= high).length >= 4) {
        return true;
      }
    }
    return false;
  }
}

final class EquityResult {
  const EquityResult._(this.trials, this.wins, this.ties, this.equity);
  final int trials;
  final int wins;
  final int ties;
  int get losses => trials - wins - ties;
  double get winProbability => wins / trials;
  double get tieProbability => ties / trials;
  final double equity;
}

abstract final class EquityCalculator {
  static EquityResult exact({
    required List<Card> hero,
    required List<Card> board,
    required List<List<Card>> opponents,
    List<Card> dead = const [],
  }) {
    _validateTable(opponents.length, board.length);
    final remaining = _remaining(hero, board, dead, opponents);
    final missing = 5 - board.length;
    if (remaining.length < missing)
      throw ArgumentError('Not enough unseen cards.');
    final runout = board.toList();
    final tally = _Tally();
    void enumerate(int start, int needed) {
      if (needed == 0) {
        tally.record(hero, runout, opponents);
        return;
      }
      for (var i = start; i <= remaining.length - needed; i++) {
        runout.add(remaining[i]);
        enumerate(i + 1, needed - 1);
        runout.removeLast();
      }
    }

    enumerate(0, missing);
    return tally.result;
  }

  static EquityResult monteCarlo({
    required List<Card> hero,
    required List<Card> board,
    List<List<Card>> knownOpponents = const [],
    int unknownOpponents = 1,
    List<Card> dead = const [],
    int iterations = 5000,
    int? seed,
  }) {
    RangeError.checkNotNegative(unknownOpponents, 'unknownOpponents');
    if (iterations < 1) throw ArgumentError.value(iterations, 'iterations');
    _validateTable(knownOpponents.length + unknownOpponents, board.length);
    final remaining = _remaining(hero, board, dead, knownOpponents);
    final boardDraws = 5 - board.length;
    final draws = boardDraws + 2 * unknownOpponents;
    if (remaining.length < draws)
      throw ArgumentError('Not enough unseen cards.');
    final random = Random(seed);
    final tally = _Tally();
    for (var trial = 0; trial < iterations; trial++) {
      for (var i = 0; i < draws; i++) {
        final j = i + random.nextInt(remaining.length - i);
        final card = remaining[i];
        remaining[i] = remaining[j];
        remaining[j] = card;
      }
      tally.record(hero, [
        ...board,
        ...remaining.take(boardDraws)
      ], [
        ...knownOpponents,
        for (var i = boardDraws; i < draws; i += 2)
          [remaining[i], remaining[i + 1]],
      ]);
    }
    return tally.result;
  }

  static void _validateTable(int opponents, int boardSize) {
    RangeError.checkValueInInterval(opponents, 1, 8, 'opponents');
    if (boardSize != 0 && (boardSize < 3 || boardSize > 5)) {
      throw ArgumentError.value(boardSize, 'board.length');
    }
  }
}

final class _Tally {
  int trials = 0, wins = 0, ties = 0;
  double shares = 0;

  void record(List<Card> hero, List<Card> board, List<List<Card>> opponents) {
    trials++;
    final heroScore = scoreDisjointHands(hero, board);
    var tiedPlayers = 1;
    for (final opponent in opponents) {
      final score = scoreDisjointHands(opponent, board);
      if (score > heroScore) return;
      if (score == heroScore) tiedPlayers++;
    }
    if (tiedPlayers == 1) {
      wins++;
    } else {
      ties++;
    }
    shares += 1 / tiedPlayers;
  }

  EquityResult get result =>
      EquityResult._(trials, wins, ties, shares / trials);
}

List<Card> _remaining(List<Card> hero, List<Card> board, List<Card> dead,
    List<List<Card>> opponents) {
  if (hero.length != 2 || opponents.any((hand) => hand.length != 2)) {
    throw ArgumentError('Each player requires exactly two hole cards.');
  }
  final known = [
    ...hero,
    ...board,
    ...dead,
    ...opponents.expand((hand) => hand)
  ];
  final unique = known.toSet();
  if (unique.length != known.length)
    throw ArgumentError('Duplicate known cards.');
  return Card.standardDeck.where((card) => !unique.contains(card)).toList();
}
