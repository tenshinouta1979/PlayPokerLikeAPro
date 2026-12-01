import 'dart:math';

import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/blackjack/blackjack_screen.dart';
import 'package:poker_mind_pro/l10n/generated/app_localizations.dart';
import 'package:poker_mind_pro/theme/app_theme.dart';

Future<void> _open(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('1-Deck Rookie Table'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('High-Roller Bankroll Run'));
  await tester.pumpAndSettle();
}

Widget _app({
  BlackjackSession? game,
  int? balance,
  int? pulseSeed,
  required Future<void> Function(int) save,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: AppTheme.dark,
  home: BlackjackScreen(
    highRollerBalance: balance,
    highRollerSession: game,
    pulseSeed: pulseSeed,
    saveHighRoller: save,
    pokerBuilder: (_) => const SizedBox.shrink(),
  ),
);

void main() {
  testWidgets(
    'warning does not block a wager; below minimum is saved and restart resets',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final game = BlackjackSession(
        startingBankroll: 2500,
        shoe: BlackjackShoe(
          deckCount: 4,
          seed: 1,
          openingCards: const [
            Card(Suit.spades, Rank.nine),
            Card(Suit.spades, Rank.ten),
            Card(Suit.spades, Rank.seven),
            Card(Suit.spades, Rank.king),
          ],
        ),
      );
      final saved = <int>[];
      Future<void> save(int balance) async {
        saved.add(balance);
      }

      await tester.pumpWidget(_app(game: game, save: save));
      await _open(tester);
      await tester.tap(find.text(r'$20'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bad Bet'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(game.bankroll, 500);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump(const Duration(milliseconds: 215));
      await tester.pumpAndSettle();
      expect(game.net, -2000);
      expect(saved.last, 500);
      expect(find.textContaining('Run over · \$5'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_app(balance: saved.last, save: save));
      await _open(tester);
      expect(find.textContaining('Run over · \$5'), findsOneWidget);
      await tester.tap(find.text(r'Restart with $1,000'));
      await tester.pumpAndSettle();
      expect(saved.last, highRollerStartingBankroll);
      expect(find.text(r'Bankroll $1,000'), findsOneWidget);
    },
  );

  testWidgets(
    'correct count plus matching next wager doubles quiz reward at settlement',
    (tester) async {
      final game = BlackjackSession(
        shoe: BlackjackShoe(deckCount: 4, seed: 29),
      );
      final seed = List.generate(
        20,
        (n) => n,
      ).firstWhere((n) => Random(n).nextInt(3) == 0);
      int? saved;
      await tester.pumpWidget(
        _app(
          game: game,
          pulseSeed: seed,
          save: (balance) async {
            saved = balance;
          },
        ),
      );
      await _open(tester);
      Future<void> hand() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        if (game.phase == BlackjackPhase.player) {
          await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
        }
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }

      await hand();
      await hand();
      expect(find.textContaining('What’s the true count'), findsOneWidget);
      final count = game.shoe.trueCount.round();
      final answer = count > 0 ? '+$count' : '$count';
      final before = game.bankroll;
      final label = RegExp(r'^\[[1-4]\]\s+' + RegExp.escape(answer) + r'$');
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              label.hasMatch(widget.properties.label ?? ''),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Correct!'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(game.bankroll, before + 200);
      final wager = highRollerRamp(highRollerWagerCount(game)) * highRollerUnit;
      await tester.ensureVisible(find.text('\$${wager ~/ 100}'));
      await tester.tap(find.text('\$${wager ~/ 100}'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2× count reward'), findsOneWidget);
      await hand();
      expect(game.bankroll, before + game.net + 400);
      expect(saved, game.bankroll);
    },
  );
}
