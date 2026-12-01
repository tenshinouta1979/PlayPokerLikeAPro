import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/shared/playing_card.dart';
import 'package:poker_mind_pro/main.dart';

void main() {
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
    await tester.pumpAndSettle();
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
          .widgetList<PlayingCard>(find.byType(PlayingCard))
          .where((card) => card.card == null),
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
    await tester.pumpAndSettle();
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
