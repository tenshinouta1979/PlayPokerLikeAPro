import 'package:flutter/material.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'card_text.dart';

class PlayingCard extends StatelessWidget {
  const PlayingCard({super.key, this.card, this.onTap, this.compact = false});
  final Card? card;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final label = card == null ? text.hiddenCard : cardLabel(text, card!);
    final visibleColor = switch (card?.suit) {
      Suit.hearts || Suit.diamonds => AppTheme.negative,
      _ => Colors.white,
    };
    final suit = switch (card?.suit) {
      Suit.spades => '♠',
      Suit.hearts => '♥',
      Suit.diamonds => '♦',
      Suit.clubs => '♣',
      null => '',
    };
    final border = BorderRadius.circular(10);
    return Semantics(
      label: onTap == null ? label : text.discardCard(label),
      button: onTap != null,
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: border,
          side: BorderSide(
            color: onTap != null
                ? AppTheme.gold
                : Theme.of(context).colorScheme.outline,
          ),
        ),
        child: InkWell(
          borderRadius: border,
          onTap: onTap,
          child: ExcludeSemantics(
            child: SizedBox(
              width: compact ? 48 : 62,
              height: compact ? 60 : 84,
              child: Center(
                child: card == null
                    ? const Icon(Icons.style_outlined, color: AppTheme.gold)
                    : Text(
                        '${card!.rank.value == 10 ? '10' : card!.rank.symbol}\n$suit',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: visibleColor,
                          fontWeight: FontWeight.bold,
                          height: 1.15,
                          fontSize: compact ? 17 : 21,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
