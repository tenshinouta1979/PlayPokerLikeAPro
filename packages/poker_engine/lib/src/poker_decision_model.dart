import 'dart:math';

import 'bots.dart';
import 'cards.dart';
import 'hand_evaluator.dart';
import 'holdem.dart';
import 'odds.dart';

typedef PokerRangeEstimate = ({
  double wins,
  double equity,
  List<double> raiseEvs,
  List<double> calledRaiseEvs,
});

typedef PokerRaise = ({int cost, int opponentCost});

abstract final class PokerDecisionModel {
  static double callEv(int pot, int cost, double equity) =>
      equity * (pot + cost) - cost;

  /// A blocker-aware heads-up model, not a prediction of hidden bot cards.
  static PokerRangeEstimate? estimate({
    required List<Card> hero,
    required List<Card> board,
    required BotStyle style,
    required ActionType? preflop,
    required ActionType? postflop,
    required int pot,
    required int seed,
    List<PokerRaise> raises = const [],
    List<bool>? potSized,
  }) {
    final profile = BotProfile.preset(style);
    final raiseRange = profile.raisingRange;
    final range = switch (preflop) {
      ActionType.bet || ActionType.raise => raiseRange,
      ActionType.call => profile.openingRange,
      _ => null,
    };
    final seen = {...hero, ...board};
    final deck =
        Card.standardDeck.where((card) => !seen.contains(card)).toList();
    final combos = <(Card, Card, int)>[];
    for (var i = 0; i < deck.length; i++) {
      for (var j = i + 1; j < deck.length; j++) {
        final a = deck[i], b = deck[j];
        if (range != null && !range.contains(a, b)) continue;
        final score = scoreDisjointHands([a, b], board);
        final category = score >> 20;
        final strong = category >= HandCategory.twoPair.index;
        final pair = category == HandCategory.pair.index;
        final weight = switch (postflop) {
          ActionType.bet || ActionType.raise => strong
              ? 4
              : pair
                  ? 2
                  : 1,
          ActionType.call => strong || pair ? 2 : 1,
          _ => 1,
        };
        final checkWeight =
            preflop == ActionType.check && !raiseRange.contains(a, b) ? 2 : 1;
        for (var copy = 0; copy < weight * checkWeight; copy++) {
          combos.add((a, b, category));
        }
      }
    }
    if (combos.isEmpty) return null;

    final random = Random(seed);
    const trials = 320;
    var wins = 0, ties = 0;
    final evs = List.filled(raises.length, 0.0);
    final called = List.filled(raises.length, 0.0);
    final callWeights = List.filled(raises.length, 0.0);
    for (var trial = 0; trial < trials; trial++) {
      final (a, b, category) = combos[random.nextInt(combos.length)];
      final runout = board.toList();
      while (runout.length < 5) {
        final card = deck[random.nextInt(deck.length)];
        if (card != a && card != b && !runout.contains(card)) runout.add(card);
      }
      final order = scoreDisjointHands(hero, runout)
          .compareTo(scoreDisjointHands([a, b], runout));
      if (order > 0) wins++;
      if (order == 0) ties++;
      final share = order > 0
          ? 1.0
          : order == 0
              ? .5
              : 0.0;
      for (var i = 0; i < raises.length; i++) {
        final raise = raises[i];
        final callRate = 1 -
            foldChance(
                style, HandCategory.values[category], potSized?[i] ?? i == 1);
        final evIfCalled = callEv(pot + raise.opponentCost, raise.cost, share);
        evs[i] += (1 - callRate) * pot + callRate * evIfCalled;
        called[i] += callRate * evIfCalled;
        callWeights[i] += callRate;
      }
    }
    return (
      wins: wins / trials,
      equity: (wins + ties / 2) / trials,
      raiseEvs: [for (final ev in evs) ev / trials],
      calledRaiseEvs: [
        for (var i = 0; i < called.length; i++) called[i] / callWeights[i],
      ],
    );
  }

  /// Fold frequency before adding a made-hand adjustment for the chosen size.
  static double foldChance(
      BotStyle style, HandCategory category, bool potSize) {
    final (half, full) = switch (style) {
      BotStyle.nit => (.45, .60),
      BotStyle.tag => (.35, .50),
      BotStyle.lag => (.28, .42),
      BotStyle.station => (.12, .22),
      BotStyle.maniac => (.22, .35),
    };
    final adjustment = switch (category) {
      HandCategory.highCard => .20,
      HandCategory.pair => 0.0,
      _ => -.30,
    };
    return ((potSize ? full : half) + adjustment).clamp(.02, .95);
  }

  static double drawChance(int outs, int unseen, int cardsToCome) =>
      PokerOdds.hitProbability(outs, unseen, draws: cardsToCome);

  /// A heads-up bet into [pot] gives the opponent this break-even equity.
  static double priceAfterBet(int pot, int bet) =>
      PokerOdds.potOdds(pot + bet, bet);
}
