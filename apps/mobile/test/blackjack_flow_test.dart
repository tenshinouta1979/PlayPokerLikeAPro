import 'dart:math';

import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/blackjack/blackjack_feedback.dart';
import 'package:poker_mind_pro/features/blackjack/blackjack_screen.dart';
import 'package:poker_mind_pro/features/blackjack/blackjack_table_art.dart';
import 'package:poker_mind_pro/main.dart';
import 'package:poker_mind_pro/l10n/generated/app_localizations.dart';
import 'package:poker_mind_pro/theme/app_theme.dart';

import 'game_navigation.dart';

void main() {
  testWidgets('dealer and player stay close together on tall screens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 980));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final game = BlackjackSession(
      shoe: BlackjackShoe(
        openingCards: const [
          Card(Suit.spades, Rank.five),
          Card(Suit.spades, Rank.six),
          Card(Suit.spades, Rank.four),
          Card(Suit.spades, Rank.queen),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: BlackjackScreen(session: game),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    final dealer = tester.getCenter(find.textContaining('Dealer · '));
    final player = tester.getCenter(find.textContaining('You · '));
    expect(player.dy - dealer.dy, inInclusiveRange(200, 400));
    expect(find.text('Hit [H]').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'Sharp pulse resumes the same decision and pays a legal deviation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final game = BlackjackSession(
        shoe: BlackjackShoe(
          deckCount: 4,
          seed: 3,
          openingCards: const [
            Card(Suit.spades, Rank.five),
            Card(Suit.spades, Rank.six),
            Card(Suit.spades, Rank.four),
            Card(Suit.spades, Rank.queen),
            Card(Suit.spades, Rank.three),
            Card(Suit.spades, Rank.nine),
            Card(Suit.spades, Rank.ten),
            Card(Suit.spades, Rank.seven),
            Card(Suit.spades, Rank.king),
          ],
        ),
      );
      final seed = List.generate(
        20,
        (n) => n,
      ).firstWhere((n) => Random(n).nextInt(3) == 0);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: BlackjackScreen(sharpSession: game, pulseSeed: seed),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('1-Deck Rookie Table'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Odds & Sharp Play'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Basic strategy: Double instead.'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final options = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(FilledButton),
      );
      expect(find.text('Odds Pulse'), findsOneWidget);
      expect(options, findsNWidgets(4));
      final odds = blackjackNextCardOdds(game)!;
      final answer =
          (100 *
                  (find.textContaining('Bust chance').evaluate().isNotEmpty
                      ? odds.bust
                      : odds.tenValue) /
                  odds.total)
              .round();
      final bankroll = game.bankroll;
      final cards = game.playerHands;
      final dealt = game.shoe.dealtCards;
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.tap(find.textContaining('~$answer%'));
      await tester.pumpAndSettle();
      expect(find.text('Correct!'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(game.phase, BlackjackPhase.player);
      expect(game.shoe.dealtCards, dealt);
      expect(game.playerHands, cards);
      expect(game.bankroll, bankroll);
      expect(find.text('You · 16'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump(const Duration(milliseconds: 215));
      await tester.pumpAndSettle();
      expect(find.text('Sharp play: Stand at TC ≥ 0 · +\$2'), findsOneWidget);
      expect(find.text('Loss · -\$10'), findsOneWidget);
      expect(game.bankroll, bankroll + 400);
    },
  );

  testWidgets(
    'pulse blocks the table, accepts a key and a tap, and awards chips',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final game = BlackjackSession(shoe: BlackjackShoe(seed: 27));
      final expected = BlackjackPulseSession(seed: 7);
      final feedback = _RecordingFeedback();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: BlackjackScreen(
            session: game,
            pulseSeed: 7,
            feedback: feedback,
            showTitleHome: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<BlackjackPulse> nextPulse() async {
        for (var hand = 0; hand < 4; hand++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(TextButton, 'Exit to title'),
                )
                .onPressed,
            isNull,
          );
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pumpAndSettle();
          if (game.phase == BlackjackPhase.player) {
            await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
          }
          for (var i = 0; i < 9 && game.phase == BlackjackPhase.dealer; i++) {
            await tester.pump(const Duration(milliseconds: 215));
          }
          expect(game.phase, BlackjackPhase.settled);
          await tester.pumpAndSettle();
          final pulse = expected.handCompleted(game.shoe);
          if (pulse != null) return pulse;
          expect(find.text('Count Pulse'), findsNothing);
        }
        throw TestFailure('No pulse within four hands');
      }

      final quiz = await nextPulse();
      expect(
        feedback.cues,
        containsAll([
          BlackjackCue.deal,
          BlackjackCue.flip,
          BlackjackCue.pulseOpen,
        ]),
      );
      expect(feedback.buzzes, contains(BlackjackBuzz.light));
      final options = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(FilledButton),
      );
      expect(options, findsNWidgets(4));
      final centers = List.generate(4, (i) => tester.getCenter(options.at(i)));
      expect(centers.map((center) => center.dy).toSet(), hasLength(1));
      expect(centers.last.dx, greaterThan(centers.first.dx));
      final dealt = game.shoe.dealtCards;
      final bankroll = game.bankroll;
      final net = game.net;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Count Pulse'), findsOneWidget);
      expect(find.text('Leave this hand?'), findsNothing);
      expect(game.shoe.dealtCards, dealt);
      expect(game.bankroll, bankroll);
      final index = quiz.choices.indexOf(quiz.answer);
      final correctKey = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ][index];
      await tester.sendKeyEvent(correctKey);
      expected.answer(quiz.answer, Duration.zero);
      await tester.pumpAndSettle();
      expect(find.textContaining('Correct!'), findsOneWidget);
      expect(
        feedback.cues,
        containsAll([BlackjackCue.correct, BlackjackCue.payout]),
      );
      expect(
        feedback.buzzes,
        containsAllInOrder([BlackjackBuzz.selection, BlackjackBuzz.medium]),
      );
      expect(game.bankroll, bankroll + 200);
      expect(game.net, net);
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();
      expect(find.text('Count Pulse'), findsNothing);
      expect(find.text('Count Streak: 1 · 1×'), findsOneWidget);

      final second = await nextPulse();
      final wrong = second.choices.indexWhere((n) => n != second.answer);
      await tester.tap(options.at(wrong));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not quite'), findsOneWidget);
      expect(feedback.cues, contains(BlackjackCue.wrong));
      expect(
        tester
            .widget<FilledButton>(options.at(wrong))
            .style!
            .backgroundColor!
            .resolve({WidgetState.disabled}),
        AppTheme.negative,
      );
      expect(
        tester
            .widget<FilledButton>(
              options.at(second.choices.indexOf(second.answer)),
            )
            .style!
            .backgroundColor!
            .resolve({WidgetState.disabled}),
        AppTheme.positive,
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Count Streak: 0 · 1×'), findsOneWidget);
    },
  );

  testWidgets('ribbon settings independently suppress and save feedback', (
    tester,
  ) async {
    final feedback = _RecordingFeedback();
    final saves = <BlackjackFeel>[];
    await tester.pumpWidget(
      PokerMindApp(
        blackjackFeedback: feedback,
        saveBlackjackFeel: (feel) async => saves.add(feel),
      ),
    );
    await tester.pumpAndSettle();
    expect(feedback.cues, isEmpty);
    expect(feedback.activations, 0);
    await openBlackjack(tester);
    expect(feedback.cues, [BlackjackCue.flip]);
    expect(feedback.activations, 1);
    feedback.cues.clear();

    Future<void> toggle(String label) async {
      await tester.tap(find.byTooltip('Table feedback'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await toggle('Sound on');
    expect(saves.last, (sound: false, haptics: true));
    expect(feedback.silences, 1);
    await toggle('Haptics on');
    expect(saves.last, (sound: false, haptics: false));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(feedback.cues, isEmpty);
    expect(feedback.buzzes, isEmpty);
  });

  testWidgets('Casino Floor has four discard segments and a separate shoe', (
    tester,
  ) async {
    await tester.pumpWidget(const PokerMindApp());
    await openBlackjack(tester);
    await tester.tap(find.text('1-Deck Rookie Table'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4-Deck Casino Floor'));
    await tester.pumpAndSettle();
    expect(find.text('Discard tray'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(4));
    final emptySegments = tester.widgetList<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(
      emptySegments.every(
        (segment) =>
            segment.value == 0 && segment.color != segment.backgroundColor,
      ),
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    if (find.text('Stand [S]').hitTestable().evaluate().isNotEmpty) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    }
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .first
          .value,
      greaterThan(0),
    );
    await tester.tap(find.text('4-Deck Casino Floor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1-Deck Rookie Table'));
    await tester.pumpAndSettle();
    expect(find.text('Discards: 0'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('Rookie is home, and keyboard plays a hand at phone width', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final session = BlackjackSession(
      shoe: BlackjackShoe(
        seed: 8,
        openingCards: const [
          Card(Suit.spades, Rank.four),
          Card(Suit.spades, Rank.ten),
          Card(Suit.spades, Rank.six),
          Card(Suit.spades, Rank.seven),
          Card(Suit.hearts, Rank.four),
        ],
      ),
    );
    await tester.pumpWidget(PokerMindApp(blackjackSession: session));
    await openBlackjack(tester);
    expect(find.text('1-Deck Rookie Table'), findsOneWidget);
    expect(find.text('Training roadmap'), findsNothing);
    await tester.tap(find.text(r'$25'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(session.bankroll, 97500);
    expect(
      tester
          .widgetList<BlackjackCard>(find.byType(BlackjackCard))
          .where((card) => card.width == 94 && card.card == null),
      hasLength(1),
    );
    expect(find.text('You · 10'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Split [P]'),
          )
          .onPressed,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.pumpAndSettle();
    expect(find.text('You · 14'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Double [D]'),
          )
          .onPressed,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Dealer · 17'), findsOneWidget);
    expect(find.text(r'Loss · -$25'), findsOneWidget);
    expect(find.text('Discards: 5'), findsOneWidget);
  });

  testWidgets('split and double shortcuts act on the highlighted hand', (
    tester,
  ) async {
    final session = BlackjackSession(
      shoe: BlackjackShoe(
        seed: 9,
        openingCards: const [
          Card(Suit.spades, Rank.eight),
          Card(Suit.spades, Rank.ten),
          Card(Suit.hearts, Rank.eight),
          Card(Suit.spades, Rank.seven),
          Card(Suit.spades, Rank.three),
          Card(Suit.spades, Rank.king),
          Card(Suit.hearts, Rank.ten),
        ],
      ),
    );
    await tester.pumpWidget(PokerMindApp(blackjackSession: session));
    await openBlackjack(tester);
    await tester.tap(find.text('Deal [Enter]'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pumpAndSettle();
    expect(find.text('Hand 1 · 11'), findsOneWidget);
    expect(find.text('Hand 2 · 18'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pumpAndSettle();
    expect(session.activeHand, 1);
    expect(find.text('Hand 1 · 21'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text(r'Win / Win · +$30'), findsOneWidget);
  });
}

class _RecordingFeedback implements BlackjackFeedback {
  final cues = <BlackjackCue>[];
  final buzzes = <BlackjackBuzz>[];
  int activations = 0;
  int silences = 0;

  @override
  void activate() => activations++;

  @override
  void play(BlackjackCue cue) => cues.add(cue);

  @override
  void silence() => silences++;

  @override
  void vibrate(BlackjackBuzz buzz) => buzzes.add(buzz);
}
