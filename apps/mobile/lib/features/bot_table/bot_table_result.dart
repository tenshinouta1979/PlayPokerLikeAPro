import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart' hide Card;

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../shared/playing_card.dart';
import 'bot_table_controller.dart';
import 'bot_table_text.dart';

enum BotTableContinuation { next, rebuy, reset }

class BotTableResult extends StatelessWidget {
  const BotTableResult({super.key, required this.controller});

  final BotTableController controller;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final view = controller.view;
    var paidPots = 0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(text.botResult, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final award in view.awards)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        award.isRefund
                            ? Icons.undo
                            : Icons.emoji_events_outlined,
                        color: award.isRefund ? null : AppTheme.gold,
                      ),
                      title: Text(
                        award.isRefund
                            ? text.botRefund
                            : paidPots++ == 0
                            ? text.botMainPot
                            : text.botSidePot(paidPots - 1),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final share in award.shares.entries)
                            Text(
                              text.botShare(
                                playerName(text, share.key),
                                chips(text, share.value),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (view.seats
                      .skip(1)
                      .any(
                        (seat) => seat.hand?.holeCards.isNotEmpty ?? false,
                      )) ...[
                    const Divider(),
                    Text(text.botShowdown, style: theme.textTheme.titleMedium),
                    Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < view.seats.length; i++)
                          if (view.seats[i].hand case final seat?
                              when !seat.folded && seat.holeCards.isNotEmpty)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(playerName(text, i)),
                                Wrap(
                                  spacing: 4,
                                  children: [
                                    for (final card in seat.holeCards)
                                      PlayingCard(card: card, compact: true),
                                  ],
                                ),
                              ],
                            ),
                      ],
                    ),
                  ],
                  const Divider(),
                  Text(text.botFeedback, style: theme.textTheme.titleMedium),
                  if (view.review.isEmpty) Text(text.botNoDecisions),
                  for (final review in view.review)
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${streetName(text, review.play.street)} · ${playName(text, review.play)}',
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            feedbackText(text, review.feedback.code),
                            style: TextStyle(
                              color: switch (review.feedback.code) {
                                CoachCode.negativeEvCall ||
                                CoachCode.foldWhenCheckAvailable ||
                                CoachCode.foldAbovePotOdds => AppTheme.negative,
                                _ => null,
                              },
                            ),
                          ),
                          Text(
                            text.botCoachEquity(equity(text, review.equity)),
                          ),
                          if (review.play.action.type == ActionType.call ||
                              (review.play.action.type == ActionType.fold &&
                                  review.feedback.requiredEquity > 0))
                            Text(
                              text.botCoachOdds(
                                equity(text, review.feedback.requiredEquity),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (controller.session.canDeal)
                  FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, BotTableContinuation.next),
                    child: Text(text.botNextHand),
                  ),
                if (controller.session.canRebuy)
                  FilledButton.tonal(
                    onPressed: () =>
                        Navigator.pop(context, BotTableContinuation.rebuy),
                    child: Text(text.botRebuy),
                  ),
                OutlinedButton(
                  onPressed: () =>
                      Navigator.pop(context, BotTableContinuation.reset),
                  child: Text(text.botReset),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
