import 'package:flutter/material.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../blackjack/blackjack_table_art.dart';
import '../ranges/range_grid.dart';
import 'bot_table_text.dart';

String _tierLabel(AppLocalizations t, StartingHandTier tier) => switch (tier) {
  StartingHandTier.premium => t.coachTierPremium,
  StartingHandTier.strong => t.coachTierStrong,
  StartingHandTier.playable => t.coachTierPlayable,
  StartingHandTier.trap => t.coachTierTrap,
  StartingHandTier.trash => t.coachTierTrash,
};

Color _tierColor(StartingHandTier tier) => switch (tier) {
  StartingHandTier.premium => AppTheme.gold,
  StartingHandTier.strong => AppTheme.positive,
  StartingHandTier.playable => const Color(0xff9fc5ff),
  StartingHandTier.trap => const Color(0xfff5ae75),
  StartingHandTier.trash => AppTheme.cardPaper,
};

Widget _tierBadge(AppLocalizations t, StartingHandTier tier) {
  final color = _tierColor(tier);
  return DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        _tierLabel(t, tier),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );
}

String _cardLabel(Card card) {
  const suits = ['♠', '♥', '♦', '♣'];
  return '${card.rank == Rank.ten ? '10' : card.rank.symbol}${suits[card.suit.index]}';
}

String _identity(AppLocalizations t, HandSummaryTag tag) => switch (tag) {
  HandSummaryTag.pair => t.coachIdentityPair,
  HandSummaryTag.highCards => t.coachIdentityHigh,
  HandSummaryTag.aceSameSuit => t.coachIdentitySuitedAce,
  HandSummaryTag.neighborsSameSuit => t.coachIdentityConnector,
  HandSummaryTag.weakerSideCard => t.coachIdentityTrap,
  HandSummaryTag.needsHelp => t.coachIdentityWeak,
};

String _nextTip(AppLocalizations t, NextStepTip tip) => switch (tip) {
  NextStepTip.pair => t.coachTipPair,
  NextStepTip.bigPair => t.coachTipBigPair,
  NextStepTip.suitedAce => t.coachTipSuitedAce,
  NextStepTip.suitedConnector => t.coachTipConnector,
  NextStepTip.highCards => t.coachTipHigh,
  NextStepTip.weakHand => t.coachTipWeak,
};

String beginnerStrengthText(AppLocalizations t, BeginnerStrength strength) {
  final made = switch (strength.made) {
    HandCategory.highCard => t.pokerBeginnerHighCard,
    HandCategory.pair => t.pokerBeginnerPair,
    HandCategory.twoPair => t.pokerBeginnerTwoPair,
    HandCategory.threeOfAKind => t.pokerBeginnerTrips,
    HandCategory.straight => t.pokerBeginnerStraight,
    HandCategory.flush => t.pokerBeginnerFlush,
    HandCategory.fullHouse => t.pokerBeginnerFullHouse,
    HandCategory.fourOfAKind => t.pokerBeginnerQuads,
    HandCategory.straightFlush => t.pokerBeginnerStraightFlush,
  };
  return switch (strength.draw) {
    BeginnerDraw.flush => t.pokerBeginnerMadeAndDraw(
      made,
      t.pokerBeginnerFlushDraw,
    ),
    BeginnerDraw.straight => t.pokerBeginnerMadeAndDraw(
      made,
      t.pokerBeginnerStraightDraw,
    ),
    null => made,
  };
}

typedef StreetDecision = ({BettingStreet street, BeginnerDecision decision});

String beginnerHandSummary(AppLocalizations t, List<StreetDecision> decisions) {
  int count(BeginnerGrade grade) =>
      decisions.where((d) => d.decision.grade == grade).length;
  return t.pokerBeginnerSummary(
    decisions.length,
    count(BeginnerGrade.good),
    count(BeginnerGrade.okay),
    count(BeginnerGrade.mistake),
  );
}

class BeginnerFeedback extends StatelessWidget {
  const BeginnerFeedback({
    super.key,
    required this.hand,
    required this.decisions,
    required this.complete,
  });

  final int hand;
  final List<StreetDecision> decisions;
  final bool complete;

  String _betterAction(AppLocalizations t, BeginnerDecision decision) =>
      switch (decision.betterAction) {
        ActionType.fold => t.botFold,
        ActionType.check => t.botCheck,
        ActionType.call => t.pokerBeginnerCall,
        ActionType.bet =>
          decision.betterTo == null
              ? t.pokerBeginnerBet
              : t.botBetTo(chips(t, decision.betterTo!)),
        ActionType.raise =>
          decision.betterTo == null
              ? t.botRaise
              : t.botRaiseTo(chips(t, decision.betterTo!)),
      };

  String _reason(AppLocalizations t, BeginnerDecision decision) =>
      switch (decision.reason) {
        BeginnerReason.preflop =>
          switch (decision.preflop!.feedback.actionReason) {
            PreflopReason.openStrong => t.coachReasonOpenStrong,
            PreflopReason.openPlayable => t.coachReasonOpenPlayable,
            PreflopReason.raiseAgain => t.coachReasonRaiseAgain,
            PreflopReason.callStrong => t.coachReasonCallStrong,
            PreflopReason.callPair => t.coachReasonCallPair,
            PreflopReason.foldAfterRaise => t.coachReasonFoldAfterRaise,
            PreflopReason.foldTrap => t.coachReasonFoldTrap,
            PreflopReason.foldWeak => t.coachReasonFoldWeak,
            PreflopReason.checkFree => t.coachReasonCheck,
            PreflopReason.callNoRaise => t.coachReasonCallNoRaise,
          },
        BeginnerReason.freeCheck => t.pokerBeginnerReasonCheck,
        BeginnerReason.modeledEv =>
          decision.grade == BeginnerGrade.good
              ? t.pokerBeginnerReasonBestEv
              : t.pokerBeginnerReasonEv(chips(t, decision.evGap!.round())),
      };

  (String, IconData, Color) _badge(
    AppLocalizations t,
    BeginnerGrade grade,
  ) => switch (grade) {
    BeginnerGrade.good => (t.pokerBeginnerGood, Icons.check, AppTheme.positive),
    BeginnerGrade.okay => (t.pokerBeginnerOkay, Icons.remove, AppTheme.gold),
    BeginnerGrade.mistake => (
      t.pokerBeginnerMistake,
      Icons.close,
      AppTheme.negative,
    ),
  };

  String _label(AppLocalizations t, StreetDecision entry) =>
      t.pokerBeginnerStreetGrade(
        streetName(t, entry.street),
        _badge(t, entry.decision.grade).$1,
      );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final latest = decisions.lastOrNull;
    final tally = complete ? beginnerHandSummary(t, decisions) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 5),
      child: SizedBox(
        height: 152,
        child: BannerPlate(
          fill: AppTheme.tableShadow,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      t.pokerBeginnerCoach,
                      style: AppTheme.display.copyWith(fontSize: 15),
                    ),
                    Text(
                      t.botHand(hand),
                      style: const TextStyle(
                        color: AppTheme.cardPaper,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    key: ValueKey(('coach-history', hand, decisions.length)),
                    primary: false,
                    padding: EdgeInsets.zero,
                    children: [
                      if (latest == null)
                        Text(
                          t.pokerBeginnerCoachEmpty,
                          style: const TextStyle(
                            color: AppTheme.cardPaper,
                            fontSize: 13,
                          ),
                        )
                      else
                        _latest(t, latest),
                      for (final entry in decisions.reversed.skip(1))
                        _earlier(t, entry),
                    ],
                  ),
                ),
                if (tally != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      tally,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.cardIvory,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _latest(AppLocalizations t, StreetDecision entry) {
    final decision = entry.decision;
    final coaching = decision.preflop;
    final action = _betterAction(t, decision);
    final reason = _reason(t, decision);
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          if (coaching == null)
            Row(
              spacing: 7,
              children: [
                _gradeBadge(t, entry),
                Flexible(
                  child: Text(
                    t.pokerBeginnerBestAction(action),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.display.copyWith(
                      color: AppTheme.cardIvory,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            )
          else
            Wrap(
              spacing: 7,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [_gradeBadge(t, entry), _tierBadge(t, coaching.tier)],
            ),
          if (coaching == null)
            Text(
              reason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.cardIvory, fontSize: 13),
            )
          else ...[
            _section(
              t.coachYourHand,
              '${_cardLabel(coaching.holeCards.$1)} ${_cardLabel(coaching.holeCards.$2)} — ${_identity(t, coaching.feedback.handSummary)}',
            ),
            _section(t.coachWhatToDo, t.coachActionAndReason(action, reason)),
            _section(t.coachNext, _nextTip(t, coaching.feedback.nextStepTip)),
          ],
        ],
      ),
    );
  }

  Widget _section(String label, String body) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$label  ',
          style: const TextStyle(
            color: AppTheme.gold,
            fontWeight: FontWeight.bold,
          ),
        ),
        TextSpan(text: body),
      ],
    ),
    style: const TextStyle(
      color: AppTheme.cardIvory,
      fontSize: 13,
      height: 1.15,
    ),
  );

  Widget _earlier(AppLocalizations t, StreetDecision entry) {
    final line = t.pokerBeginnerEarlierDecision(
      _label(t, entry),
      _betterAction(t, entry.decision),
      _reason(t, entry.decision),
    );
    return Tooltip(
      message: line,
      child: Text(
        line,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppTheme.cardPaper, fontSize: 12),
      ),
    );
  }

  Widget _gradeBadge(AppLocalizations t, StreetDecision entry) {
    final (_, icon, color) = _badge(t, entry.decision.grade);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            Icon(icon, color: color, size: 14),
            Text(
              _label(t, entry),
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BeginnerChartDialog extends StatelessWidget {
  const BeginnerChartDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Dialog(
      backgroundColor: AppTheme.tableShadow,
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(
                t.pokerBeginnerChart,
                style: AppTheme.display.copyWith(fontSize: 23),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  for (final tier in StartingHandTier.values)
                    _tierBadge(t, tier),
                ],
              ),
              RangeGrid(
                selected: const {},
                cellAccent: (cell) {
                  final tier =
                      startingHands[HandRange.notationForCell(cell)]!.$1;
                  return (_tierColor(tier), _tierLabel(t, tier));
                },
              ),
              Text(t.pokerBeginnerChartLegend, textAlign: TextAlign.center),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t.closeAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
