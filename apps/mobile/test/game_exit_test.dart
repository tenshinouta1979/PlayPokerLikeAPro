import 'dart:async';

import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/navigation/game_title_screen.dart';
import 'package:poker_mind_pro/l10n/generated/app_localizations.dart';
import 'package:poker_mind_pro/main.dart';
import 'package:poker_mind_pro/theme/app_theme.dart';

Future<void> _pumpTitle(WidgetTester tester, {Widget? app}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(app ?? const PokerMindApp());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Only confirmed exit requests termination, with farewell if blocked',
    (tester) async {
      final termination = Completer<bool>();
      var requests = 0;
      await _pumpTitle(
        tester,
        app: MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: GameTitleScreen(
            onSelect: (_, _) async {},
            requestTermination: () {
              requests++;
              return termination.future;
            },
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Exit PokerMind Pro?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Choose your game'), findsOneWidget);
      expect(find.text('Thanks for playing'), findsNothing);
      expect(requests, 0);

      final exit = find.widgetWithText(OutlinedButton, 'Exit');
      await tester.ensureVisible(exit);
      await tester.tap(exit);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Exit'));
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.text('Thanks for playing'), findsNothing);
      termination.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Thanks for playing'), findsOneWidget);
      await tester.tap(find.text('Back to title'));
      await tester.pumpAndSettle();
      expect(find.text('Choose your game'), findsOneWidget);
    },
  );

  testWidgets(
    'Android exit calls SystemNavigator only after confirmation',
    (tester) async {
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      Iterable<MethodCall> exits() =>
          calls.where((call) => call.method == 'SystemNavigator.pop');
      await _pumpTitle(tester);
      final exit = find.widgetWithText(OutlinedButton, 'Exit');
      await tester.ensureVisible(exit);
      await tester.tap(exit);
      await tester.pumpAndSettle();
      expect(exits(), isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Exit'));
      await tester.pumpAndSettle();
      expect(exits(), hasLength(1));
      expect(find.text('Thanks for playing'), findsNothing);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets('Blackjack Escape confirms abandoning an active hand', (
    tester,
  ) async {
    final game = BlackjackSession(
      shoe: BlackjackShoe(
        seed: 0,
        openingCards: const [
          Card(Suit.spades, Rank.five),
          Card(Suit.spades, Rank.six),
          Card(Suit.spades, Rank.four),
          Card(Suit.spades, Rank.queen),
        ],
      ),
    );
    await _pumpTitle(tester, app: PokerMindApp(blackjackSession: game));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Choose your game'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(game.phase, BlackjackPhase.player);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Leave this hand?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(game.phase, BlackjackPhase.player);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Exit to title'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your game'), findsOneWidget);
    expect(find.text('Thanks for playing'), findsNothing);
  });

  testWidgets('Navigator back returns from a table to the game picker', (
    tester,
  ) async {
    await _pumpTitle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    expect(find.text('1-Deck Rookie Table'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Choose your game'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    expect(find.text('Poker · Hold’em'), findsOneWidget);
  });
}
