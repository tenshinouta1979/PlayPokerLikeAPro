import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('all 169 starting hands have metadata in grid order', () {
    final entries = List.generate(169, HandRange.notationForCell);
    expect(startingHands.keys, entries);
    expect(startingHands.values.map((hand) => hand.$1).toSet(),
        StartingHandTier.values.toSet());
    for (final first in Card.standardDeck) {
      for (final second in Card.standardDeck.where((c) => c.id > first.id)) {
        final cell = HandRange.cellFor(first, second);
        expect(startingHandFor(first, second), startingHands[entries[cell]]);
      }
    }
  });

  test('hand-first examples distinguish tier, situation and next step', () {
    PreflopCoaching grade(
            Rank high, Rank low, PreflopPotState pot, ActionType action,
            {bool suited = false, bool free = false, bool canRaise = true}) =>
        CoachingEngine.evaluate([
          Card(Suit.hearts, high),
          Card(suited ? Suit.hearts : Suit.clubs, low),
        ], pot, action, canCheck: free, canRaise: canRaise);
    const open = PreflopPotState.unopened;
    const raised = PreflopPotState.facingOpen;
    final kingEight = grade(Rank.king, Rank.eight, open, ActionType.fold);
    expect(kingEight.tier, StartingHandTier.trap);
    expect(kingEight.feedback.handSummary, HandSummaryTag.weakerSideCard);
    expect(kingEight.isOptimal, isTrue);
    final eightSeven =
        grade(Rank.eight, Rank.seven, raised, ActionType.call, suited: true);
    expect(eightSeven.tier, StartingHandTier.playable);
    expect(eightSeven.recommendedAction, PreflopAction.fold);
    expect(eightSeven.feedback.actionReason, PreflopReason.foldAfterRaise);
    expect(eightSeven.feedback.nextStepTip, NextStepTip.suitedConnector);
    expect(eightSeven.isOptimal, isFalse);
    final aceJack = grade(Rank.ace, Rank.jack, open, ActionType.raise);
    expect(aceJack.tier, StartingHandTier.strong);
    expect(aceJack.recommendedAction, PreflopAction.raise);
    expect(
        grade(Rank.ace, Rank.jack, raised, ActionType.call).isOptimal, isTrue);
    final fives = grade(Rank.five, Rank.five, raised, ActionType.call);
    expect(fives.recommendedAction, PreflopAction.call);
    expect(fives.feedback.nextStepTip, NextStepTip.pair);
    expect(
        grade(Rank.ace, Rank.king, raised, ActionType.raise).isOptimal, isTrue);
    expect(
        grade(Rank.ace, Rank.king, raised, ActionType.call, canRaise: false)
            .isOptimal,
        isTrue);
    final free =
        grade(Rank.seven, Rank.two, open, ActionType.check, free: true);
    expect(free.recommendedAction, PreflopAction.call);
    expect(free.isOptimal, isTrue);
    expect(free.feedback.actionReason, PreflopReason.checkFree);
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
