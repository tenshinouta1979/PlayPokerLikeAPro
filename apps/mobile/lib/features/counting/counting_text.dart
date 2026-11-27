import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';

String stageLabel(AppLocalizations text, CountingStage stage) =>
    switch (stage) {
      CountingStage.mini => text.stageMini,
      CountingStage.half => text.stageHalf,
      CountingStage.full => text.stageFull,
    };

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

String targetLabel(AppLocalizations text, CardTarget target) =>
    switch (target) {
      CardTarget(rank: final rank?) => rankLabel(text, rank),
      CardTarget(suit: final suit?) => suitLabel(text, suit),
      CardTarget(minimumRank: final rank?) => text.rankOrHigher(
        rankLabel(text, rank),
      ),
      _ => throw StateError('Missing card target.'),
    };

String countQuestionLabel(AppLocalizations text, CardTarget target) {
  final minimum = target.minimumRank;
  return minimum == null
      ? text.countQuestion(targetLabel(text, target))
      : text.countAtLeastQuestion(rankLabel(text, minimum));
}

String cardLabel(AppLocalizations text, Card card) =>
    text.cardName(rankLabel(text, card.rank), suitLabel(text, card.suit));
