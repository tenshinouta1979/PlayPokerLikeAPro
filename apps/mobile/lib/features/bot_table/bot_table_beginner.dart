import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../blackjack/blackjack_table_art.dart';
import '../ranges/range_grid.dart';
import 'bot_table_text.dart';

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
    required this.decision,
    required this.summary,
    required this.street,
  });

  final StreetDecision? decision;
  final String? summary;
  final BettingStreet street;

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
        BeginnerReason.openRange => t.pokerBeginnerReasonOpen,
        BeginnerReason.facingOpen => t.pokerBeginnerReasonFacing,
        BeginnerReason.facingReraise => t.pokerBeginnerReasonReraise,
        BeginnerReason.freeCheck => t.pokerBeginnerReasonCheck,
        BeginnerReason.modeledEv =>
          decision.grade == BeginnerGrade.good
              ? t.pokerBeginnerReasonBestEv
              : t.pokerBeginnerReasonEv(chips(t, decision.evGap!.round())),
      };

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final latest = decision?.decision;
    final oldStreet =
        decision != null &&
        street != BettingStreet.complete &&
        decision!.street != street;
    final (label, icon, color) = switch (latest?.grade) {
      BeginnerGrade.good => (
        t.pokerBeginnerGood,
        Icons.check,
        AppTheme.positive,
      ),
      BeginnerGrade.okay => (t.pokerBeginnerOkay, Icons.remove, AppTheme.gold),
      BeginnerGrade.mistake => (
        t.pokerBeginnerMistake,
        Icons.close,
        AppTheme.negative,
      ),
      null => (t.pokerBeginnerHandSummary, Icons.list_alt, AppTheme.cardPaper),
    };
    final detail = summary;
    final headline = oldStreet
        ? t.pokerBeginnerNewStreet(streetName(t, street))
        : latest == null
        ? label
        : t.pokerBeginnerBestAction(_betterAction(t, latest));
    final badgeColor = oldStreet ? AppTheme.steel : color;
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        child: latest == null && detail == null
            ? const SizedBox.expand()
            : Semantics(
                key: ValueKey((decision, oldStreet ? street : null, detail)),
                liveRegion: true,
                child: BannerPlate(
                  fill: AppTheme.tableShadow,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 2,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 8,
                          children: [
                            if (latest != null)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: .13),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    spacing: 3,
                                    children: [
                                      Icon(icon, color: badgeColor, size: 14),
                                      Text(
                                        t.pokerBeginnerStreetGrade(
                                          streetName(t, decision!.street),
                                          label,
                                        ),
                                        style: TextStyle(
                                          color: badgeColor,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            Flexible(
                              child: Text(
                                headline,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.display.copyWith(
                                  color: AppTheme.cardIvory,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (latest != null && !oldStreet)
                          Text(
                            _reason(t, latest),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.cardIvory,
                              fontSize: 13,
                              height: 1.1,
                            ),
                          ),
                        if (detail != null)
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.cardPaper,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class BeginnerChartDialog extends StatefulWidget {
  const BeginnerChartDialog({super.key, required this.position});

  final TablePosition position;

  @override
  State<BeginnerChartDialog> createState() => _BeginnerChartDialogState();
}

class _BeginnerChartDialogState extends State<BeginnerChartDialog> {
  late var _position = widget.position;
  var _chart = BeginnerChart.open;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final chartLabels = {
      BeginnerChart.open: t.pokerBeginnerOpen,
      BeginnerChart.call: t.pokerBeginnerChartCall,
      BeginnerChart.threeBet: t.pokerBeginnerThreeBet,
    };
    return Dialog(
      backgroundColor: AppTheme.tableShadow,
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Text(
                t.pokerBeginnerChart,
                style: AppTheme.display.copyWith(fontSize: 23),
              ),
              Wrap(
                spacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  DropdownButton<TablePosition>(
                    value: _position,
                    items: [
                      for (final position in TablePosition.values)
                        DropdownMenuItem(
                          value: position,
                          child: Text(positionName(t, position)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _position = value!),
                  ),
                  DropdownButton<BeginnerChart>(
                    value: _chart,
                    items: [
                      for (final entry in chartLabels.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    onChanged: (value) => setState(() => _chart = value!),
                  ),
                ],
              ),
              RangeGrid(selected: PokerBeginner.chart(_position, _chart).cells),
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
