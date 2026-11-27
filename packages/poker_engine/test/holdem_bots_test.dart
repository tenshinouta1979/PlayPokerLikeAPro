import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('heads-up blinds, action order, street transitions and view privacy',
      () {
    final hand = HoldemHand(
        stacks: [100, 100], button: 0, smallBlind: 1, bigBlind: 2, seed: 3);
    final initial = hand.view(viewer: 0);
    expect(initial.actor, 0);
    expect(initial.pot, 3);
    expect(initial.actions!.toCall, 1);
    expect(initial.seats[0].holeCards, hasLength(2));
    expect(initial.seats[1].holeCards, isEmpty);
    expect(() => hand.act(1, const PlayerAction.check()), throwsStateError);
    expect(() => hand.act(0, const PlayerAction.check()), throwsStateError);
    hand.act(0, const PlayerAction.call());
    expect(hand.view().actor, 1);
    hand.act(1, const PlayerAction.check());
    expect(hand.view().street, BettingStreet.flop);
    expect(hand.view().board, hasLength(3));
    for (final street in [
      BettingStreet.flop,
      BettingStreet.turn,
      BettingStreet.river
    ]) {
      expect(hand.view().street, street);
      expect(hand.view().actor, 1);
      hand.act(1, const PlayerAction.check());
      hand.act(0, const PlayerAction.check());
    }
    final result = hand.view();
    expect(result.street, BettingStreet.complete);
    expect(result.board, hasLength(5));
    expect(result.awards.single.amount, 4);
    expect(
        result.seats
            .expand((seat) => seat.holeCards)
            .followedBy(result.board)
            .toSet(),
        hasLength(9));
    expect(initial.board, isEmpty);
    expect(initial.seats[0].stack, 99);
    expect(result.seats.fold(0, (sum, seat) => sum + seat.stack), 200);
  });

  test('a short all-in does not reopen a previously acted player’s raise', () {
    final hand = HoldemHand(
        stacks: [100, 100, 7], button: 0, smallBlind: 1, bigBlind: 2, seed: 19);
    expect(() => hand.act(0, const PlayerAction.raiseTo(3)), throwsStateError);
    hand.act(0, const PlayerAction.raiseTo(6));
    expect(hand.view().actions!.minTo, 10);
    hand.act(1, const PlayerAction.call());
    expect(hand.view().actions!.minTo, 7);
    hand.act(2, const PlayerAction.raiseTo(7));
    expect(hand.view().actions!.toCall, 1);
    expect(hand.view().actions!.aggression, isNull);
    expect(() => hand.act(0, const PlayerAction.raiseTo(11)), throwsStateError);
    hand.act(0, const PlayerAction.call());
    hand.act(1, const PlayerAction.call());
    expect(hand.view().street, BettingStreet.flop);
    expect(hand.view().pot, 21);
    expect(hand.view().actions!.aggression, ActionType.bet);
  });

  test('cumulative short all-ins reopen betting at the last full raise size',
      () {
    final hand = HoldemHand(
        stacks: [100, 100, 7, 10],
        button: 1,
        smallBlind: 1,
        bigBlind: 2,
        seed: 5);
    hand.act(0, const PlayerAction.raiseTo(6));
    hand.act(1, const PlayerAction.call());
    hand.act(2, const PlayerAction.raiseTo(7));
    hand.act(3, const PlayerAction.raiseTo(10));
    expect(hand.view().actor, 0);
    expect(hand.view().actions!.aggression, ActionType.raise);
    expect(hand.view().actions!.minTo, 14);
  });

  test('unequal all-ins award main and side pots only to eligible seats', () {
    final hand = HoldemHand(
        stacks: [20, 50, 100], button: 0, smallBlind: 1, bigBlind: 2, seed: 10);
    hand.act(0, const PlayerAction.raiseTo(20));
    hand.act(1, const PlayerAction.raiseTo(50));
    expect(hand.view().actions!.aggression, isNull);
    hand.act(2, const PlayerAction.call());
    final result = hand.view();
    expect(result.street, BettingStreet.complete);
    expect(result.awards.map((award) => award.amount), [60, 60]);
    final ranks = [
      for (final seat in result.seats)
        HandEvaluator.evaluate([...seat.holeCards, ...result.board]).value,
    ];
    final best = (ranks.toList()..sort()).last;
    expect(result.awards.first.shares.keys.toSet(), {
      for (var i = 0; i < ranks.length; i++)
        if (ranks[i] == best) i,
    });
    final sideBest = ranks[1] > ranks[2] ? ranks[1] : ranks[2];
    expect(result.awards.last.shares.keys.toSet(), {
      for (var i = 1; i < ranks.length; i++)
        if (ranks[i] == sideBest) i,
    });
    expect(result.seats.fold(0, (sum, seat) => sum + seat.stack), 170);
  });

  test('uncalled chips are refunded and a fold does not reveal hands', () {
    HoldemHand deal() => HoldemHand(
        stacks: [100, 20], button: 0, smallBlind: 1, bigBlind: 2, seed: 10);
    final call = deal();
    call.act(0, const PlayerAction.raiseTo(100));
    expect(call.view().actions!.toCall, 18);
    call.act(1, const PlayerAction.call());
    final refund = call.view().awards.singleWhere((award) => award.isRefund);
    expect(refund.shares, {0: 80});
    final fold = deal();
    fold.act(0, const PlayerAction.fold());
    expect(fold.view().street, BettingStreet.complete);
    expect(fold.view().board, isEmpty);
    expect(fold.view().seats.every((seat) => seat.holeCards.isEmpty), isTrue);
    expect(fold.view().seats.map((seat) => seat.stack), [99, 21]);
  });

  test('one survivor receives a single pot from unequal contributions', () {
    final hand = HoldemHand(
        stacks: [1000, 1000, 1000], button: 0, smallBlind: 50, bigBlind: 100);
    hand.act(0, const PlayerAction.call());
    hand.act(1, const PlayerAction.fold());
    hand.act(2, const PlayerAction.check());
    hand.act(2, const PlayerAction.check());
    hand.act(0, const PlayerAction.fold());
    final award = hand.view().awards.single;
    expect(award.isRefund, isFalse);
    expect(award.shares, {2: 250});
  });

  test('seeded bots finish hands legally across seat counts and conserve chips',
      () {
    expect(BotProfile.nit.openingRange.fraction, closeTo(.10, .01));
    expect(BotProfile.nit.openingRange.combinationCount,
        lessThan(BotProfile.maniac.openingRange.combinationCount));
    final bot = BotDecisionEngine(seed: 6);
    for (var n = 2; n <= 9; n++) {
      for (var seed = 0; seed < 10; seed++) {
        final stacks = List.generate(n, (i) => 5 + i * 13);
        final hand = HoldemHand(
            stacks: stacks,
            button: seed % n,
            smallBlind: 1,
            bigBlind: 2,
            seed: seed);
        var steps = 0;
        while (true) {
          final actor = hand.view().actor;
          if (actor == null) break;
          expect(steps++, lessThan(200));
          final profile = BotProfile.preset(
              BotStyle.values[actor % BotStyle.values.length]);
          final view = hand.view(viewer: actor);
          hand.act(actor, bot.decide(view, profile, equityIterations: 12));
        }
        expect(hand.view().street, BettingStreet.complete);
        expect(
            hand.view().seats.map((seat) => seat.stack).reduce((a, b) => a + b),
            stacks.reduce((a, b) => a + b));
      }
    }
    final hand = HoldemHand(
        stacks: [100, 100], button: 0, smallBlind: 1, bigBlind: 2, seed: 18);
    expect(() => bot.decide(hand.view(), BotProfile.tag), throwsArgumentError);
    final first =
        BotDecisionEngine(seed: 1).decide(hand.view(viewer: 0), BotProfile.tag);
    final second =
        BotDecisionEngine(seed: 1).decide(hand.view(viewer: 0), BotProfile.tag);
    expect((first.type, first.amount), (second.type, second.amount));
  });

  test('preflop range inclusion does not override an overpriced call', () {
    final weak = HandRange.parse('72o');
    final hand = Iterable.generate(
        1000,
        (seed) => HoldemHand(
              stacks: [100, 100, 100],
              button: 0,
              smallBlind: 1,
              bigBlind: 2,
              seed: seed,
            )).firstWhere((hand) {
      final cards = hand.view(viewer: 2).seats[2].holeCards;
      return weak.contains(cards.first, cards.last);
    });
    hand.act(0, const PlayerAction.raiseTo(100));
    hand.act(1, const PlayerAction.fold());
    final permissive =
        BotProfile(vpip: 1, pfr: 0, aggressionFactor: 1, bluffFrequency: 0);
    final action =
        BotDecisionEngine(seed: 3).decide(hand.view(viewer: 2), permissive);
    expect(action.type, ActionType.fold);
  });

  test('bots never fold when checking is free', () {
    for (var seed = 0; seed < 16; seed++) {
      final hand = HoldemHand(
          stacks: [1000, 1000],
          button: 0,
          smallBlind: 50,
          bigBlind: 100,
          seed: seed);
      hand.act(0, const PlayerAction.call());
      for (final style in BotStyle.values) {
        final preflop = hand.view(viewer: 1);
        expect(preflop.actions!.canCheck, isTrue);
        expect(
            BotDecisionEngine(seed: seed)
                .decide(preflop, BotProfile.preset(style), equityIterations: 16)
                .type,
            isNot(ActionType.fold));
      }
      hand.act(1, const PlayerAction.check());
      for (final style in BotStyle.values) {
        final flop = hand.view(viewer: 1);
        expect(flop.street, BettingStreet.flop);
        expect(flop.actions!.canCheck, isTrue);
        expect(
            BotDecisionEngine(seed: seed)
                .decide(flop, BotProfile.preset(style), equityIterations: 16)
                .type,
            isNot(ActionType.fold));
      }
    }
  });

  test('coach flags free folds and folds comfortably above call pot odds', () {
    CoachFeedback fold(double equity, int toCall) => EvCoach.evaluate(
          action: ActionType.fold,
          equity: equity,
          pot: 200,
          risk: 0,
          toCall: toCall,
        );
    expect(fold(.718, 0).code, CoachCode.foldWhenCheckAvailable);
    expect(fold(0, 0).code, CoachCode.foldWhenCheckAvailable);
    final strong = fold(.4, 100);
    expect(strong.code, CoachCode.foldAbovePotOdds);
    expect(strong.requiredEquity, closeTo(1 / 3, 1e-12));
    expect(strong.modeledEv, 0);
    expect(fold(.37, 100).code, CoachCode.ok);
    expect(fold(.18, 100).code, CoachCode.ok);
  });

  test('coach returns localizable codes and numerical EV instead of prose', () {
    final bad = EvCoach.evaluate(
        action: ActionType.call, equity: .18, pot: 200, risk: 100);
    expect(bad.code, CoachCode.negativeEvCall);
    expect(bad.requiredEquity, closeTo(1 / 3, 1e-12));
    expect(bad.modeledEv, closeTo(-46, 1e-12));
    expect(
        EvCoach.evaluate(
                action: ActionType.check, equity: .75, pot: 100, risk: 0)
            .code,
        CoachCode.missedValue);
    expect(
        EvCoach.evaluate(action: ActionType.bet, equity: .8, pot: 100, risk: 9)
            .code,
        CoachCode.missedValue);
    expect(
        EvCoach.evaluate(action: ActionType.bet, equity: .8, pot: 100, risk: 10)
            .code,
        CoachCode.ok);
  });
}
