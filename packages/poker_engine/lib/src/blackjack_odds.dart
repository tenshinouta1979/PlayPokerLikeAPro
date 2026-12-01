import 'blackjack.dart';
import 'cards.dart';

typedef BlackjackOdds = ({int bust, int tenValue, int total});

BlackjackOdds? blackjackNextCardOdds(BlackjackSession game) {
  if (game.phase != BlackjackPhase.player || game.shoe.remaining == 0) {
    return null;
  }
  final hand = game.playerHands[game.activeHand];
  final up = blackjackRankValue(game.dealerCards.first!.rank);
  final unseen = {
    for (final rank in Rank.values) rank: game.shoe.deckCount * 4
  };
  for (final card in game.shoe.exposedCards) {
    unseen[card.rank] = unseen[card.rank]! - 1;
  }
  bool canBeHole(Rank rank) {
    final value = blackjackRankValue(rank);
    return up + value != 21;
  }

  // The dealer has peeked. Count ordered (eligible hole, next card) pairs,
  // without using the identity of the actual hole or the order of the shoe.
  final holeChoices = unseen.entries.fold(
    0,
    (sum, entry) => sum + (canBeHole(entry.key) ? entry.value : 0),
  );
  var bust = 0;
  var tenValue = 0;
  for (final entry in unseen.entries) {
    if (entry.value == 0) continue;
    final weight = entry.value * (holeChoices - (canBeHole(entry.key) ? 1 : 0));
    if (blackjackRankValue(entry.key) == 10) tenValue += weight;
    if (blackjackValue([...hand, Card(Suit.spades, entry.key)]).total > 21) {
      bust += weight;
    }
  }
  return (
    bust: bust,
    tenValue: tenValue,
    total: holeChoices * game.shoe.remaining
  );
}
