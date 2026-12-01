import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../blackjack/blackjack_pulse_dialog.dart';
import '../blackjack/blackjack_table_art.dart';
import 'bot_table_text.dart';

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
    String signed(int value) =>
        value > 0 ? '+${numbers.format(value)}' : numbers.format(value);
    final question = switch (pulse.kind) {
      PokerPulseKind.potOdds => t.pokerAskPotOdds,
      PokerPulseKind.winChance => t.pokerAskWinChance,
      PokerPulseKind.drawOdds =>
        pulse.draw == HandCategory.flush
            ? t.pokerAskFlushDraw
            : t.pokerAskStraightDraw,
      PokerPulseKind.decision => t.pokerAskDecision(
        percent(pulse.equityPercent!),
      ),
      PokerPulseKind.bestAction => t.pokerAskBestAction,
      PokerPulseKind.betSizing => t.pokerAskSizing(
        percent(pulse.equityPercent!),
      ),
      PokerPulseKind.callEv => t.pokerAskCallEv(percent(pulse.equityPercent!)),
    };
    String choiceLabel(int value) => switch (pulse.kind) {
      PokerPulseKind.betSizing => numbers.format(value),
      PokerPulseKind.callEv => signed(value),
      PokerPulseKind.potOdds ||
      PokerPulseKind.winChance ||
      PokerPulseKind.drawOdds => percent(value),
      PokerPulseKind.bestAction => switch (value) {
        0 => t.botFold,
        1 => t.pokerPulseCall,
        2 => t.pokerRaiseHalf,
        _ => t.pokerRaiseFull,
      },
      PokerPulseKind.decision => value < 2 ? t.pokerPulseCall : t.botFold,
    };
    String? choiceCaption(int value) => switch (pulse.kind) {
      PokerPulseKind.decision =>
        value.isEven ? t.pokerEquityEnough : t.pokerEquityLow,
      PokerPulseKind.bestAction when value >= 2 => t.botRaise,
      _ => null,
    };
    final showPot =
        pulse.kind != PokerPulseKind.drawOdds &&
        pulse.kind != PokerPulseKind.winChance;
    final showCards =
        !isDecision &&
        pulse.kind != PokerPulseKind.potOdds &&
        pulse.kind != PokerPulseKind.callEv &&
        pulse.kind != PokerPulseKind.betSizing;

    return TablePulseDialog(
      title: t.pokerPulse,
      question: question,
      hint: pulse.kind == PokerPulseKind.bestAction ? t.pokerActionModel : null,
      alignment: isDecision ? Alignment.topCenter : Alignment.center,
      details: Wrap(
        spacing: 10,
        runSpacing: 4,
        alignment: WrapAlignment.center,
        children: [
          if (showPot) Text(t.botPot(numbers.format(spot.pot))),
          if (showPot && spot.legal!.toCall > 0)
            Text(t.botCall(numbers.format(spot.legal!.toCall))),
          if (pulse.opponent case final seat? when !isDecision) ...[
            Text(playerName(t, seat)),
            for (final play in [pulse.preflopPlay, pulse.postflopPlay])
              if (play != null)
                Text(
                  t.pokerRangePlay(
                    streetName(t, play.street),
                    playName(t, play),
                  ),
                ),
          ],
          if (showCards)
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
        final detail = switch (pulse.kind) {
          PokerPulseKind.decision => t.pokerDecisionFeedback(
            percent(pulse.equityPercent!),
            percent(pulse.potOddsPercent!),
            signed(pulse.evChips!),
          ),
          PokerPulseKind.drawOdds => t.pokerDrawFeedback(
            equity(t, pulse.drawProbability!),
            pulse.outs!,
            pulse.cardsToCome! * 2,
            percents.format(
              PokerOdds.ruleOfTwoAndFour(
                pulse.outs!,
                cardsToCome: pulse.cardsToCome!,
              ),
            ),
          ),
          PokerPulseKind.betSizing => t.pokerSizingFeedback(
            value,
            equity(t, PokerOdds.potOdds(spot.pot + pulse.answer, pulse.answer)),
            percent(pulse.equityPercent!),
          ),
          PokerPulseKind.bestAction => t.pokerPulseEv(signed(pulse.evChips!)),
          _ => reward.correct ? value : null,
        };
        return detail == null ? result : t.pokerPulseResult(result, detail);
      },
    );
  }
}
