import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/bot_table/bot_table_controller.dart';
import 'package:poker_mind_pro/features/bot_table/bot_table_screen.dart';
import 'package:poker_mind_pro/features/bot_table/poker_pulse_dialog.dart';
import 'package:poker_mind_pro/l10n/generated/app_localizations.dart';
import 'package:poker_mind_pro/main.dart';
import 'package:poker_mind_pro/theme/app_theme.dart';

Finder _metaContaining(String text) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && (widget.message?.contains(text) ?? false),
);

void main() {
  for (final size in [
    const Size(390, 844),
    const Size(360, 640),
    const Size(480, 980),
    const Size(480, 1200),
  ]) {
    testWidgets(
      'Coach retains past decisions without moving the table at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        late BotTableController controller;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BotTableScreen(
              createController: () => controller = BotTableController(
                seed: 15,
                move: (turn) => SynchronousFuture(decideBotTableTurn(turn)),
                analyze: (turn) => SynchronousFuture(analyzeBotTableHero(turn)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final call = controller.view.legal!.toCall;
        await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
        await tester.pumpAndSettle();
        expect(find.text('Starting-hand chart'), findsOneWidget);
        expect(find.text('AKs'), findsOneWidget);
        expect(find.text('Premium'), findsOneWidget);
        expect(find.text('Conditional'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        final board = find.byKey(const ValueKey('poker-board'));
        final hero = find.byKey(const ValueKey('poker-hero-cards'));
        final coach = find.byKey(const ValueKey('poker-coach'));
        final actions = find.byKey(const ValueKey('poker-action-bar'));
        final stageRect = tester.getRect(
          find.byKey(const ValueKey('poker-stage')),
        );
        final boardRect = tester.getRect(board);
        final heroRect = tester.getRect(hero);
        final coachRect = tester.getRect(coach);
        final actionsRect = tester.getRect(actions);
        void expectStable() {
          expect(tester.getRect(board), boardRect);
          expect(tester.getRect(hero), heroRect);
          expect(tester.getRect(coach), coachRect);
          expect(tester.getRect(actions), actionsRect);
        }

        expect(coachRect.bottom, lessThan(boardRect.top));
        expect(boardRect.bottom, lessThan(heroRect.top));
        expect(stageRect.height, lessThanOrEqualTo(610));
        expect(stageRect.contains(boardRect.center), isTrue);
        expect(find.textContaining('Best play:'), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, 'Call $call [C]'));
        await tester.pumpAndSettle();
        expect(controller.view.street, BettingStreet.flop);
        expect(find.widgetWithText(FilledButton, 'Check [C]'), findsOneWidget);
        expectStable();
        expect(find.textContaining('Preflop · '), findsOneWidget);
        expect(find.text('Flop'), findsOneWidget);
        expect(
          find.textContaining('Your hand', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('What to do', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Next  ', findRichText: true),
          findsOneWidget,
        );
        expect(_metaContaining('1/100 · Goal 70%'), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.pumpAndSettle();
        expect(find.text('Flop · Mistake'), findsOneWidget);
        expect(find.text('Best play: Check'), findsOneWidget);
        expect(find.textContaining('2 decisions:'), findsOneWidget);
        expect(_metaContaining('2/100 · Goal 70%'), findsOneWidget);
        expect(find.textContaining('Checking costs nothing'), findsOneWidget);
        expect(find.textContaining('Preflop · '), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expectStable();
        expect(
          controller.session.history.single.review.last.feedback.code,
          CoachCode.foldWhenCheckAvailable,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Hand 1'), findsOneWidget);
        expect(find.textContaining('2 decisions:'), findsOneWidget);
        expect(find.text('Best play: Check'), findsOneWidget);
        expectStable();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.pumpAndSettle();
        expect(find.text('Hand 2'), findsOneWidget);
        expect(find.textContaining('2 decisions:'), findsNothing);
        expectStable();
      },
    );
  }

  testWidgets('title language switches the table and records the preference', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final saved = <String>[];
    await tester.pumpWidget(
      PokerMindApp(
        initialLanguage: 'en',
        saveLanguage: (language) async => saved.add(language),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('한국어'));
    await tester.tap(find.text('한국어'));
    await tester.pumpAndSettle();
    expect(find.text('포커마인드 프로'), findsOneWidget);
    expect(saved, ['ko']);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    expect(find.text('포커 · 홀덤'), findsOneWidget);
    expect(find.text('코치'), findsOneWidget);
  });

  testWidgets(
    'HUD starts off, preset commits a keyboard raise, and Enter deals again',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      late BotTableController controller;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BotTableScreen(
            createController: () => controller = BotTableController(
              seed: 15,
              move: (turn) => SynchronousFuture(decideBotTableTurn(turn)),
              analyze: (turn) => SynchronousFuture(analyzeBotTableHero(turn)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final view = controller.view;
      expect(view.heroTurn, isTrue);
      expect(find.text('You · Button'), findsOneWidget);
      expect(find.textContaining('Pot odds'), findsNothing);
      await tester.tap(find.byTooltip('Table settings'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.ancestor(
          of: find.text('Coach HUD'),
          matching: find.byWidgetPredicate(
            (widget) => widget is CheckedPopupMenuItem,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Pot odds ${(view.potOdds! * 100).toStringAsFixed(1)}%'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      expect(find.textContaining('75% pot [2]'), findsOneWidget);
      expect(find.textContaining('All-in [4]'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pumpAndSettle();
      for (var turn = 0; !controller.view.complete && turn < 12; turn++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.pumpAndSettle();
      }
      expect(controller.view.complete, isTrue);
      expect(
        controller.session.history.single.review.first.play.action,
        isA<PlayerAction>()
            .having((action) => action.type, 'type', ActionType.raise)
            .having(
              (action) => action.amount,
              'amount',
              view.targetForPotFraction(.75),
            ),
      );
      expect(find.textContaining('Good,'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.textContaining('#2 ·'), findsOneWidget);
    },
  );

  for (final fixture in [
    (seed: 66, hand: 2, street: BettingStreet.flop, previous: 225, paid: 0),
    (seed: 1, hand: 1, street: BettingStreet.preflop, previous: 100, paid: 100),
  ]) {
    testWidgets(
      'hero seat and button agree on the current ${fixture.street.name} call',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        late BotTableController controller;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BotTableScreen(
              pulseSeed: 24,
              createController: () => controller = BotTableController(
                seed: fixture.seed,
                move: (turn) => SynchronousFuture(decideBotTableTurn(turn)),
                analyze: (turn) =>
                    SynchronousFuture(analyzeBotTableHero(turn, iterations: 1)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (fixture.hand == 2) {
          while (!controller.view.complete) {
            expect(controller.ready, isTrue);
            await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
            await tester.pumpAndSettle();
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
          await tester.pumpAndSettle();
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.pumpAndSettle();

        final view = controller.view;
        expect(controller.ready, isTrue);
        expect(view.street, fixture.street);
        expect(
          view.actions.lastWhere((action) => action.seat == 0).chipsAdded,
          fixture.previous,
        );
        final paid = view.seats.first.hand!.streetContribution;
        expect(paid, fixture.paid);
        final betTo = view.actions
            .lastWhere(
              (action) =>
                  action.street == view.street && action.action.amount != null,
            )
            .action
            .amount!;
        final toCall = betTo - paid;
        expect(view.legal!.toCall, toCall);
        final callLabel = find.text('Call $toCall');
        expect(
          find.descendant(of: find.byType(BotTableScreen), matching: callLabel),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(FilledButton, 'Call $toCall [C]'),
          findsOneWidget,
        );
        expect(find.text('Call ${fixture.previous}'), findsNothing);
      },
    );
  }

  testWidgets('Poker pulse pauses actions and resumes the same decision', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BotTableController controller;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BotTableScreen(
          pulseSeed: 24,
          createController: () => controller = BotTableController(
            seed: 66,
            move: (turn) => SynchronousFuture(decideBotTableTurn(turn)),
            analyze: (turn) =>
                SynchronousFuture(analyzeBotTableHero(turn, iterations: 1)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final popup = find.byType(PokerPulseDialog);
    for (var action = 0; action < 48 && popup.evaluate().isEmpty; action++) {
      await tester.sendKeyEvent(
        controller.view.complete
            ? LogicalKeyboardKey.enter
            : LogicalKeyboardKey.keyC,
      );
      await tester.pumpAndSettle();
    }
    expect(find.text('Poker Pulse'), findsOneWidget);
    final before = controller.view;
    expect(before.heroTurn, isTrue);
    expect(before.street, anyOf(BettingStreet.flop, BettingStreet.turn));
    void expectSameDecision() {
      final current = controller.view;
      expect(current.number, before.number);
      expect(current.street, before.street);
      expect(current.actor, before.actor);
      expect(current.board, before.board);
      expect(current.pot, before.pot);
      expect(current.legal!.toCall, before.legal!.toCall);
      expect(current.actions, before.actions);
      expect(current.seats.first.stack, before.seats.first.stack);
    }

    for (final key in [
      LogicalKeyboardKey.keyF,
      LogicalKeyboardKey.keyC,
      LogicalKeyboardKey.keyR,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.escape,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(popup, findsOneWidget);
      expectSameDecision();
    }
    final pulse = tester.widget<PokerPulseDialog>(popup).pulse;
    final keys = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    await tester.sendKeyEvent(keys[pulse.choices.indexOf(pulse.answer)]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Correct!'), findsOneWidget);
    expectSameDecision();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    if (pulse.followUp case final followUp?) {
      expect(tester.widget<PokerPulseDialog>(popup).pulse, followUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      expectSameDecision();
      await tester.sendKeyEvent(
        keys[followUp.choices.indexOf(followUp.answer)],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }
    expect(popup, findsNothing);
    expect(
      _metaContaining(pulse.followUp == null ? 'Streak 1' : 'Streak 2'),
      findsOneWidget,
    );
    expect(
      _metaContaining(
        pulse.followUp == null ? '+35 quiz chips' : '+80 quiz chips',
      ),
      findsOneWidget,
    );
    expect(_metaContaining('Fast +10'), findsOneWidget);
    expectSameDecision();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();
    expect(
      controller.view.actions[before.actions.length].action.type,
      ActionType.fold,
    );
  });

  for (final correct in [true, false]) {
    testWidgets(
      'decision percentages only appear after a ${correct ? 'correct' : 'missed'} answer',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final table = BotTableSession(
          seed: 66,
          stacks: [10000, 0, 10000, 0, 0, 0],
        );
        final (spot, pulse) = _continuationSpot(table);
        final toCall = spot.legal!.toCall;
        final choice = correct
            ? pulse.answer
            : pulse.choices.firstWhere((value) => value != pulse.answer);
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: PokerPulseDialog(
              pulse: pulse,
              spot: spot,
              onAnswer: (choice, _) {
                expect(choice, correct ? pulse.answer : isNot(pulse.answer));
                return (correct: correct, fast: false, streak: 0, chips: 0);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Pot: ${spot.pot}'), findsOneWidget);
        expect(find.text('Call $toCall'), findsOneWidget);
        expect(find.textContaining('%'), findsOneWidget);
        expect(
          find.text('About ${pulse.equityPercent}% equity. Call or fold?'),
          findsOneWidget,
        );
        expect(
          find.textContaining('need ${pulse.potOddsPercent}%'),
          findsNothing,
        );
        expect(find.textContaining(' EV'), findsNothing);
        final keys = [
          LogicalKeyboardKey.digit1,
          LogicalKeyboardKey.digit2,
          LogicalKeyboardKey.digit3,
          LogicalKeyboardKey.digit4,
        ];
        await tester.sendKeyEvent(keys[pulse.choices.indexOf(choice)]);
        await tester.pumpAndSettle();
        final result = correct
            ? 'Correct!'
            : pulse.answer == 0
            ? 'Not quite — the answer was Call · Enough equity.'
            : 'Not quite — the answer was Fold · Too little equity.';
        expect(
          find.textContaining(
            '$result · Est. equity ${pulse.equityPercent}% · need ${pulse.potOddsPercent}% · call ',
          ),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('Only the last hovered or keyboard-focused title card lifts', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const PokerMindApp());
    await tester.pumpAndSettle();
    final blackjack = find.text('Blackjack');
    final poker = find.text('Poker');
    final blackjackCenter = tester.getCenter(blackjack);
    final pokerCenter = tester.getCenter(poker);
    void expectActive(Finder? active) {
      for (final card in [blackjack, poker]) {
        final face = tester.widget<AnimatedContainer>(
          find.ancestor(of: card, matching: find.byType(AnimatedContainer)),
        );
        final shape =
            (face.decoration! as ShapeDecoration).shape as OutlinedBorder;
        expect(
          shape.side.color,
          card == active ? AppTheme.cardIvory : AppTheme.cardInk,
        );
        expect(
          face.transform!.getTranslation().y,
          card == active ? lessThan(0) : 0,
        );
      }
    }

    expectActive(null);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(pokerCenter);
    await tester.pumpAndSettle();
    expectActive(poker);
    await mouse.moveTo(blackjackCenter);
    await tester.pumpAndSettle();
    expectActive(blackjack);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expectActive(poker);
    await mouse.moveTo(blackjackCenter + const Offset(1, 0));
    await tester.pumpAndSettle();
    expectActive(blackjack);
    await mouse.moveTo(const Offset(10, 10));
    await tester.pumpAndSettle();
    expectActive(null);
  });

  testWidgets('Title opens Hold’em by key and Blackjack by Enter', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const PokerMindApp());
    await tester.pumpAndSettle();
    expect(find.text('PokerMind Pro'), findsOneWidget);
    expect(find.text('Blackjack'), findsOneWidget);
    expect(find.text('Poker'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    expect(find.text('Poker · Hold’em'), findsOneWidget);
    expect(find.text('Hand 1'), findsOneWidget);
    expect(find.text('Training roadmap'), findsNothing);
    await tester.tap(find.text('Exit to title'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your game'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Leave this hand?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Hand 1'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Exit to title'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your game'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('1-Deck Rookie Table'), findsOneWidget);
    await tester.tap(find.text('Exit to title'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    expect(find.text('1-Deck Rookie Table'), findsOneWidget);
  });
}

(BotTableView, PokerPulse) _continuationSpot(BotTableSession table) {
  while (table.view.number < 30) {
    final view = table.view;
    if (PokerPulse.generate(PokerPulseKind.decision, view, seed: 42)
        case final pulse?) {
      return (view, pulse);
    }
    if (view.complete) {
      if (!table.canDeal) table.rebuyBusted();
      table.deal();
    } else if (view.heroTurn) {
      final turn = table.turn();
      table.actHero(
        turn,
        view.legal!.canCheck
            ? const PlayerAction.check()
            : const PlayerAction.call(),
        analyzeBotTableHero(turn, iterations: 1),
      );
    } else {
      table.applyBotMove(decideBotTableTurn(table.turn()));
    }
  }
  throw StateError('No continuation spot for the seeded game.');
}
