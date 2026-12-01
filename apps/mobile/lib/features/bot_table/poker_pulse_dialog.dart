import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../blackjack/blackjack_pulse_dialog.dart';
import '../blackjack/blackjack_table_art.dart';

class PokerPulseDialog extends StatelessWidget {
  const PokerPulseDialog({
    super.key,
    required this.pulse,
    required this.spot,
    required this.onAnswer,
  });

  final PokerPulse pulse;
  final BotTableView spot;
  final PokerPulseReward Function(int, Duration) onAnswer;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final numbers = NumberFormat.decimalPattern(t.localeName);
    final percents = NumberFormat.percentPattern(t.localeName);
    final isDecision = pulse.kind == PokerPulseKind.decision;
    String percent(int value) => percents.format(value / 100);
    final question = switch (pulse.kind) {
      PokerPulseKind.outs => t.pokerAskOuts,
      PokerPulseKind.potOdds => t.pokerAskPotOdds,
      PokerPulseKind.winChance => t.pokerAskWinChance(
        spot.seats.where((seat) => seat.hand?.folded == false).length - 1,
      ),
      PokerPulseKind.handStrength => t.pokerAskStrength,
      PokerPulseKind.cardsSeen => t.pokerAskSeen(switch (pulse.suit) {
        Suit.spades => t.suitSpades,
        Suit.hearts => t.suitHearts,
        Suit.diamonds => t.suitDiamonds,
        Suit.clubs => t.suitClubs,
        null => switch (pulse.rank!) {
          Rank.jack => t.rankJack,
          Rank.queen => t.rankQueen,
          Rank.king => t.rankKing,
          Rank.ace => t.rankAce,
          final rank => t.rankNumber(rank.value),
        },
      }),
      PokerPulseKind.decision => t.pokerAskDecision,
    };
    String choiceLabel(int value) => switch (pulse.kind) {
      PokerPulseKind.outs || PokerPulseKind.cardsSeen => numbers.format(value),
      PokerPulseKind.potOdds || PokerPulseKind.winChance => percent(value),
      PokerPulseKind.handStrength => switch (HandCategory.values[value]) {
        HandCategory.highCard => t.pokerHighCard,
        HandCategory.pair => t.pokerOnePair,
        HandCategory.twoPair => t.pokerTwoPair,
        HandCategory.threeOfAKind => t.pokerTrips,
        HandCategory.straight => t.pokerStraight,
        HandCategory.flush => t.pokerFlush,
        HandCategory.fullHouse => t.pokerFullHouse,
        HandCategory.fourOfAKind => t.pokerQuads,
        HandCategory.straightFlush => t.pokerStraightFlush,
      },
      PokerPulseKind.decision => value < 2 ? t.pokerPulseCall : t.botFold,
    };
    String? choiceCaption(int value) => !isDecision
        ? null
        : value.isEven
        ? t.pokerEquityEnough
        : t.pokerEquityLow;

    return TablePulseDialog(
      title: t.pokerPulse,
      question: question,
      alignment: isDecision ? Alignment.topCenter : Alignment.center,
      details: switch (pulse.kind) {
        PokerPulseKind.potOdds || PokerPulseKind.decision => Wrap(
          spacing: 12,
          alignment: WrapAlignment.center,
          children: [
            Text(t.botPot(numbers.format(spot.pot))),
            Text(t.botCall(numbers.format(spot.legal!.toCall))),
          ],
        ),
        _ => Wrap(
          spacing: 14,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final cards in [spot.seats.first.hand!.holeCards, spot.board])
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 3,
                children: [
                  for (final card in cards)
                    BlackjackCard(card: card, width: 35),
                ],
              ),
          ],
        ),
      },
      choices: [
        for (final value in pulse.choices)
          (value: choiceLabel(value), caption: choiceCaption(value)),
      ],
      correctIndex: pulse.choices.indexOf(pulse.answer),
      onAnswer: (index, elapsed) {
        final reward = onAnswer(pulse.choices[index], elapsed);
        final value = choiceLabel(pulse.answer);
        final caption = choiceCaption(pulse.answer);
        final result = reward.correct
            ? t.bjCorrect
            : t.bjIncorrect(caption == null ? value : '$value · $caption');
        return isDecision
            ? t.pokerDecisionFeedback(
                result,
                percent(pulse.equityPercent!),
                percent(pulse.potOddsPercent!),
              )
            : result;
      },
    );
  }
}
