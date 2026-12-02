import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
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

String beginnerHandSummary(
  AppLocalizations t,
  List<BeginnerDecision> decisions,
) {
  int count(BeginnerGrade grade) =>
      decisions.where((d) => d.grade == grade).length;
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
    required this.expanded,
    required this.onToggle,
  });

  final BeginnerDecision decision;
  final bool expanded;
  final VoidCallback onToggle;

  String _betterAction(AppLocalizations t) => switch (decision.betterAction) {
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

  String _cue(AppLocalizations t) => switch (decision.reason) {
    BeginnerReason.openRange => t.pokerBeginnerCueOpen,
    BeginnerReason.facingOpen => t.pokerBeginnerCueFacing,
    BeginnerReason.facingReraise => t.pokerBeginnerCueReraise,
    BeginnerReason.freeCheck => t.pokerBeginnerCueCheck,
    BeginnerReason.modeledEv => t.pokerBeginnerCueEv,
  };

  String _reason(AppLocalizations t) => switch (decision.reason) {
    BeginnerReason.openRange => t.pokerBeginnerReasonOpen,
    BeginnerReason.facingOpen => t.pokerBeginnerReasonFacing,
    BeginnerReason.facingReraise => t.pokerBeginnerReasonReraise,
    BeginnerReason.freeCheck => t.pokerBeginnerReasonCheck,
    BeginnerReason.modeledEv => t.pokerBeginnerReasonEv(
      chips(t, decision.evGap!.round()),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return switch (decision.grade) {
      BeginnerGrade.good => Semantics(
        liveRegion: true,
        child: Icon(
          Icons.check,
          semanticLabel: t.pokerBeginnerGood,
          color: AppTheme.positive,
          size: 18,
        ),
      ),
      BeginnerGrade.okay => Semantics(
        liveRegion: true,
        child: Text(t.pokerBeginnerOkay, textAlign: TextAlign.center),
      ),
      BeginnerGrade.mistake => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            expanded: expanded,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.cardIvory,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onToggle,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      t.pokerBeginnerMistake(_betterAction(t), _cue(t)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
              child: Text(
                _reason(t),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppTheme.cardPaper),
              ),
            ),
        ],
      ),
    };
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
