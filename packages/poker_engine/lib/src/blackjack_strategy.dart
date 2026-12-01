import 'blackjack.dart';
import 'cards.dart';

typedef BlackjackStrategy = ({
  BlackjackAction basic,
  BlackjackAction recommended,
  int? deviationThreshold,
});

BlackjackStrategy? blackjackSharpPlay(BlackjackSession game) {
  if (game.phase != BlackjackPhase.player) return null;
  return blackjackStrategy(
    hand: game.playerHands[game.activeHand],
    dealerUp: game.dealerCards.first!.rank,
    legal: game.legalActions,
    trueCount: game.shoe.trueCount,
  );
}

BlackjackStrategy blackjackStrategy({
  required List<Card> hand,
  required Rank dealerUp,
  required Set<BlackjackAction> legal,
  required double trueCount,
}) {
  const hit = BlackjackAction.hit;
  const stand = BlackjackAction.stand;
  const doubleDown = BlackjackAction.doubleDown;
  final value = blackjackValue(hand);
  final up = blackjackRankValue(dealerUp);
  final basic = _basic(hand, value, up, legal);
  final (alternative, threshold) = switch ((value.soft, value.total, up)) {
    (false, 16, 10) => (stand, 0),
    (false, 15, 10) => (stand, 4),
    (false, 12, 3) => (stand, 2),
    (false, 12, 2) => (stand, 3),
    (false, 10, 10) => (doubleDown, 4),
    (false, 11, 11) => (doubleDown, 1),
    _ => (null, null),
  };
  if (basic == hit &&
      threshold != null &&
      trueCount >= threshold &&
      legal.contains(alternative)) {
    return (
      basic: basic,
      recommended: alternative!,
      deviationThreshold: threshold
    );
  }
  return (basic: basic, recommended: basic, deviationThreshold: null);
}

BlackjackAction _basic(
  List<Card> hand,
  BlackjackValue value,
  int up,
  Set<BlackjackAction> legal,
) {
  const hit = BlackjackAction.hit;
  const stand = BlackjackAction.stand;
  const doubleDown = BlackjackAction.doubleDown;
  if (legal.contains(BlackjackAction.split) &&
      hand.length == 2 &&
      hand.first.rank == hand.last.rank &&
      (switch (hand.first.rank) {
        Rank.ace || Rank.eight => true,
        Rank.two || Rank.three || Rank.seven => up <= 7,
        Rank.four => up == 5 || up == 6,
        Rank.six => up <= 6,
        Rank.nine => up <= 6 || up == 8 || up == 9,
        _ => false,
      })) {
    return BlackjackAction.split;
  }
  BlackjackAction doubleOr(BlackjackAction fallback) =>
      legal.contains(doubleDown) ? doubleDown : fallback;
  final total = value.total;
  if (value.soft) {
    return switch (total) {
      >= 19 => stand,
      18 when up >= 3 && up <= 6 => doubleOr(stand),
      18 => up <= 8 ? stand : hit,
      17 when up >= 3 && up <= 6 => doubleOr(hit),
      15 || 16 when up == 4 || up == 5 || up == 6 => doubleOr(hit),
      13 || 14 when up == 5 || up == 6 => doubleOr(hit),
      _ => hit,
    };
  }
  return switch (total) {
    >= 17 => stand,
    >= 13 => up <= 6 ? stand : hit,
    12 => up >= 4 && up <= 6 ? stand : hit,
    11 when up <= 10 => doubleOr(hit),
    10 when up <= 9 => doubleOr(hit),
    9 when up >= 3 && up <= 6 => doubleOr(hit),
    _ => hit,
  };
}
