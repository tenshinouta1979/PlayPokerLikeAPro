import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('the range honors blockers and changes with persona and betting', () {
    const hero = [Card(Suit.spades, Rank.ace), Card(Suit.spades, Rank.queen)];
    const board = [
      Card(Suit.hearts, Rank.ace),
      Card(Suit.diamonds, Rank.king),
      Card(Suit.clubs, Rank.two),
    ];
    PokerRangeEstimate model(BotStyle style, ActionType pre, ActionType post) =>
        PokerDecisionModel.estimate(
          hero: hero,
          board: board,
          style: style,
          preflop: pre,
          postflop: post,
          pot: 450,
          seed: 42,
          raises: const [(cost: 450, opponentCost: 300)],
        )!;
    final tag = model(BotStyle.tag, ActionType.raise, ActionType.bet);
    final repeat = model(BotStyle.tag, ActionType.raise, ActionType.bet);
    expect(tag.equity, repeat.equity);
    expect(tag.raiseEvs, repeat.raiseEvs);
    expect(tag.equity,
        isNot(model(BotStyle.nit, ActionType.raise, ActionType.bet).equity));
    expect(tag.equity,
        isNot(model(BotStyle.tag, ActionType.call, ActionType.bet).equity));
    expect(tag.equity,
        isNot(model(BotStyle.tag, ActionType.raise, ActionType.check).equity));
    expect(
        model(BotStyle.nit, ActionType.check, ActionType.check).equity,
        isNot(
            model(BotStyle.maniac, ActionType.check, ActionType.check).equity));
    expect(tag.equity, greaterThanOrEqualTo(tag.wins));
    final royal = PokerDecisionModel.estimate(
      hero: hero,
      board: const [
        Card(Suit.spades, Rank.king),
        Card(Suit.spades, Rank.jack),
        Card(Suit.spades, Rank.ten),
      ],
      style: BotStyle.nit,
      preflop: ActionType.raise,
      postflop: ActionType.bet,
      pot: 450,
      seed: 42,
    );
    expect((royal!.wins, royal.equity), (1.0, 1.0));
  });

  test('EV, draw odds and fold-response boundaries', () {
    expect(PokerDecisionModel.callEv(450, 150, .30), 30);
    expect(PokerDecisionModel.callEv(450, 150, .25), 0);
    expect(PokerDecisionModel.callEv(450, 150, .20), -30);
    expect(PokerDecisionModel.drawChance(9, 46, 1), closeTo(9 / 46, 1e-12));
    expect(PokerDecisionModel.drawChance(9, 47, 2), closeTo(.349676, 1e-6));
    expect(PokerDecisionModel.priceAfterBet(450, 150), .20);
    expect(
        PokerDecisionModel.foldChance(
            BotStyle.station, HandCategory.twoPair, false),
        .02);
    for (final style in BotStyle.values) {
      for (final category in HandCategory.values) {
        final half = PokerDecisionModel.foldChance(style, category, false);
        final full = PokerDecisionModel.foldChance(style, category, true);
        expect(half, inInclusiveRange(.02, .95));
        expect(full, inInclusiveRange(half, .95));
      }
    }
    final royal = PokerDecisionModel.estimate(
      hero: const [Card(Suit.spades, Rank.ace), Card(Suit.spades, Rank.king)],
      board: const [
        Card(Suit.spades, Rank.queen),
        Card(Suit.spades, Rank.jack),
        Card(Suit.spades, Rank.ten),
        Card(Suit.clubs, Rank.two),
        Card(Suit.clubs, Rank.three),
      ],
      style: BotStyle.tag,
      preflop: ActionType.raise,
      postflop: ActionType.bet,
      pot: 450,
      seed: 42,
      raises: const [(cost: 450, opponentCost: 300)],
    )!;
    expect(royal.calledRaiseEvs.single, closeTo(750, 1e-9));
    expect(royal.raiseEvs.single, inExclusiveRange(450, 750));
  });

  test('all pulse kinds give four seeded options and grade the public drill',
      () {
    final table = BotTableSession(seed: 66, stacks: [10000, 0, 10000, 0, 0, 0]);
    final seen = <PokerPulseKind>{};
    while (
        seen.length < PokerPulseKind.values.length && table.view.number < 80) {
      final view = table.view;
      if (view.heroTurn) {
        for (final kind
            in PokerPulseKind.values.where((kind) => !seen.contains(kind))) {
          final pulse = PokerPulse.generate(kind, view, seed: 42);
          if (pulse == null) continue;
          seen.add(kind);
          expect(view.street, anyOf(BettingStreet.flop, BettingStreet.turn));
          expect(pulse.choices.toSet(), hasLength(4));
          expect(pulse.choices, contains(pulse.answer));
          final repeat = PokerPulse.generate(kind, view, seed: 42)!;
          expect(pulse.choices, repeat.choices);
          expect(pulse.answer, repeat.answer);
          if ([
            PokerPulseKind.winChance,
            PokerPulseKind.drawOdds,
            PokerPulseKind.potOdds
          ].contains(kind)) {
            final sorted = pulse.choices.toList()..sort();
            for (var i = 1; i < sorted.length; i++) {
              expect(sorted[i] - sorted[i - 1], greaterThanOrEqualTo(5));
            }
            expect(sorted, everyElement(inInclusiveRange(0, 100)));
          }
          final call = view.legal!.toCall;
          switch (kind) {
            case PokerPulseKind.potOdds:
              expect(pulse.answer, (100 * call / (view.pot + call)).round());
              expect(pulse.followUp?.kind, PokerPulseKind.decision);
            case PokerPulseKind.decision:
              expect(pulse.answer,
                  pulse.equityPercent! > pulse.potOddsPercent! ? 0 : 3);
              expect(pulse.evChips!.sign, pulse.answer == 0 ? 1 : -1);
            case PokerPulseKind.callEv:
              expect(
                  pulse.answer,
                  ((view.pot + call) * pulse.equityPercent! / 100 - call)
                      .round());
            case PokerPulseKind.betSizing:
              final choices = pulse.choices.toList()..sort();
              expect(
                  pulse.answer,
                  choices.firstWhere((bet) =>
                      bet / (view.pot + 2 * bet) > pulse.equityPercent! / 100));
            case PokerPulseKind.drawOdds:
              expect(
                  pulse.answer,
                  (100 *
                          (1 -
                              [
                                for (var i = 0; i < pulse.cardsToCome!; i++)
                                  1 -
                                      pulse.outs! /
                                          (50 - view.board.length - i),
                              ].reduce((a, b) => a * b)))
                      .round());
            case PokerPulseKind.bestAction:
              expect(pulse.evChips, isNonNegative);
              expect(view.legal!.aggression, ActionType.raise);
            case PokerPulseKind.winChance:
              expect(pulse.opponent, 2);
          }
        }
      }
      _advance(table);
    }
    expect(seen, PokerPulseKind.values.toSet());
  });

  test(
      'scheduler waits for a live turn, preserves follow-ups and rewards answers',
      () {
    final table = BotTableSession(seed: 66);
    final pulses = PokerPulseSession(seed: 24);
    final repeat = PokerPulseSession(seed: 24);
    var offers = 0;
    var lastHand = 0;
    var pendingBonus = 0;
    while (table.view.number <= 30 && offers < 2) {
      final view = table.view;
      final pulse = pulses.atDecision(view);
      expect(pulse?.choices, repeat.atDecision(view)?.choices);
      if (pulse != null) {
        expect(view.heroTurn, isTrue);
        expect(view.street, anyOf(BettingStreet.flop, BettingStreet.turn));
        expect(view.number - lastHand, greaterThanOrEqualTo(2));
        lastHand = view.number;
        expect(pulses.atDecision(view), isNull);
        final answer = offers++ == 0
            ? pulse.answer
            : pulse.choices.firstWhere((value) => value != pulse.answer);
        final reward = pulses.answer(answer, const Duration(seconds: 2));
        expect(reward, repeat.answer(answer, const Duration(seconds: 2)));
        expect(
            reward,
            offers == 1
                ? (correct: true, fast: true, streak: 1, chips: 35)
                : (correct: false, fast: false, streak: 0, chips: 0));
        expect(pulses.atDecision(view), isNull);
        if (pulse.followUp case final followUp?) {
          expect(pulses.pending, followUp);
          final miss =
              followUp.choices.firstWhere((value) => value != followUp.answer);
          expect(pulses.answer(miss, Duration.zero),
              repeat.answer(miss, Duration.zero));
          expect(pulses.pending, isNull);
        }
        if (reward.correct) {
          pendingBonus = reward.chips;
          table.awardHeroBonus(reward.chips);
        }
      }
      final balance = view.seats.first.stack;
      _advance(table);
      if (view.complete && pendingBonus > 0) {
        final hero = table.view.seats.first;
        expect(hero.stack + hero.hand!.contribution, balance + pendingBonus);
        pendingBonus = 0;
      }
    }
    expect(offers, 2);
    expect(pulses.bonus, 35);
    expect(pendingBonus, 0);
  });
}

void _advance(BotTableSession table) {
  final view = table.view;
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
        analyzeBotTableHero(turn, iterations: 1));
  } else {
    table.applyBotMove(decideBotTableTurn(table.turn()));
  }
}
