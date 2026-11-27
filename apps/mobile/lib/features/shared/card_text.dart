import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';

String rankLabel(AppLocalizations text, Rank rank) => switch (rank) {
  Rank.jack => text.rankJack,
  Rank.queen => text.rankQueen,
  Rank.king => text.rankKing,
  Rank.ace => text.rankAce,
  _ => text.rankNumber(rank.value),
};

String suitLabel(AppLocalizations text, Suit suit) => switch (suit) {
  Suit.spades => text.suitSpades,
  Suit.hearts => text.suitHearts,
  Suit.diamonds => text.suitDiamonds,
  Suit.clubs => text.suitClubs,
};

String cardLabel(AppLocalizations text, Card card) =>
    text.cardName(rankLabel(text, card.rank), suitLabel(text, card.suit));
