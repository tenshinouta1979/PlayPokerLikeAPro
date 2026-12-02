import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('position and prior raises change the same starting-hand decision', () {
    const pocketFours = [
      Card(Suit.hearts, Rank.four),
      Card(Suit.clubs, Rank.four)
    ];
    const kings = [Card(Suit.hearts, Rank.king), Card(Suit.clubs, Rank.king)];
    ActionType best(TablePosition position, List<Card> hole, int raises,
            {bool free = false}) =>
        PokerBeginner.preflopAction(
          position: position,
          hole: hole,
          raises: raises,
          canCheck: free,
          canRaise: true,
        );
    expect(best(TablePosition.underTheGun, pocketFours, 0), ActionType.fold);
    expect(best(TablePosition.button, pocketFours, 0), ActionType.raise);
    expect(best(TablePosition.button, pocketFours, 1), ActionType.fold);
    expect(best(TablePosition.bigBlind, pocketFours, 1), ActionType.call);
    expect(best(TablePosition.smallBlind, kings, 1), ActionType.raise);
    expect(best(TablePosition.smallBlind, kings, 2), ActionType.raise);
    expect(best(TablePosition.bigBlind, pocketFours, 0, free: true),
        ActionType.raise);
    for (final seat in TablePosition.values) {
      expect(
          PokerBeginner.chart(seat, BeginnerChart.call).cells.intersection(
              PokerBeginner.chart(seat, BeginnerChart.threeBet).cells),
          isEmpty);
    }
  });

  test('known cards identify made strength and a current flush draw', () {
    const hole = [Card(Suit.hearts, Rank.ace), Card(Suit.hearts, Rank.nine)];
    const board = [
      Card(Suit.hearts, Rank.seven),
      Card(Suit.hearts, Rank.three),
      Card(Suit.clubs, Rank.ace),
    ];
    expect(PokerBeginner.strength(hole, board),
        (made: HandCategory.pair, draw: BeginnerDraw.flush));
    expect(
        PokerBeginner.strength(hole, [
          ...board,
          const Card(Suit.clubs, Rank.nine),
          const Card(Suit.spades, Rank.king),
        ]),
        (made: HandCategory.twoPair, draw: null));
  });

  test('live decisions are deterministic and grade on all four streets', () {
    final table = BotTableSession(seed: 15);
    final streets = <BettingStreet>{};
    for (var hand = 0; hand < 14 && streets.length < 4; hand++) {
      while (!table.view.complete) {
        final turn = table.turn();
        final view = table.view;
        if (!view.heroTurn) {
          table.applyBotMove(decideBotTableTurn(turn));
          continue;
        }
        final analysis = analyzeBotTableHero(turn, iterations: 48);
        final action = view.legal!.canCheck
            ? const PlayerAction.check()
            : const PlayerAction.call();
        final result = PokerBeginner.grade(view, action, analysis);
        expect(PokerBeginner.grade(view, action, analysis), result);
        if (view.street != BettingStreet.preflop) {
          expect(result.evGap, greaterThanOrEqualTo(0));
          if (view.legal!.canCheck) {
            final fold =
                PokerBeginner.grade(view, const PlayerAction.fold(), analysis);
            expect(fold.grade, BeginnerGrade.mistake);
            expect(fold.betterAction, ActionType.check);
          }
        }
        streets.add(view.street);
        table.actHero(turn, action, analysis);
      }
      table.rebuyBusted();
      table.deal();
    }
    expect(streets, {
      BettingStreet.preflop,
      BettingStreet.flop,
      BettingStreet.turn,
      BettingStreet.river
    });
  });
}
