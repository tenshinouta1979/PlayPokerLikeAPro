import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../shared/card_text.dart';

String stageLabel(AppLocalizations text, CountingStage stage) =>
    switch (stage) {
      CountingStage.mini => text.stageMini,
      CountingStage.half => text.stageHalf,
      CountingStage.full => text.stageFull,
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
