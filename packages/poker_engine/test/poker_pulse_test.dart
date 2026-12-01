import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

const _hero = [Card(Suit.spades, Rank.ace), Card(Suit.spades, Rank.queen)];
const _flop = [
  Card(Suit.hearts, Rank.ace),
  Card(Suit.diamonds, Rank.queen),
  Card(Suit.clubs, Rank.two),
];
const _royal = [
  Card(Suit.spades, Rank.king),
  Card(Suit.spades, Rank.jack),
  Card(Suit.spades, Rank.ten),
];

PokerPulse? _question(PokerPulseKind kind,
        {List<Card> hero = _hero,
        List<Card> board = _flop,
        int toCall = 100,
        int opponents = 1,
        int seed = 42}) =>
    PokerPulse.generate(kind,
        hero: hero,
        board: board,
        pot: 300,
        toCall: toCall,
        opponents: opponents,
        seed: seed);

void main() {
  test('visible cards and the call price give the correct fixed answers', () {
    expect(_question(PokerPulseKind.outs)!.answer, 4);
    expect(_question(PokerPulseKind.handStrength)!.answer,
        HandCategory.twoPair.index);
    expect(_question(PokerPulseKind.potOdds)!.answer, 25);
    expect(_question(PokerPulseKind.potOdds, toCall: 0), isNull);
    expect(_question(PokerPulseKind.decision, toCall: 0), isNull);
    expect(_question(PokerPulseKind.outs, board: []), isNull);
    final sources = <String>{};
    for (var seed = 0; seed < 20; seed++) {
      final question = _question(PokerPulseKind.cardsSeen, seed: seed)!;
      final seen = [..._hero, ..._flop];
      expect(
          question.answer,
          question.suit != null
              ? seen.where((card) => card.suit == question.suit).length
              : seen.where((card) => card.rank == question.rank).length);
      sources.add(question.suit != null ? 'suit' : 'rank');
    }
    expect(sources, {'suit', 'rank'});
  });

  test('royal flush wins outright; the decision compares equity and price', () {
    expect(_question(PokerPulseKind.winChance, board: _royal)!.answer, 100);
    final call = _question(PokerPulseKind.decision, board: _royal)!;
    expect(
        (call.answer, call.equityPercent, call.potOddsPercent), (0, 100, 25));
    final fold = _question(PokerPulseKind.decision,
        hero: [Card(Suit.clubs, Rank.two), Card(Suit.hearts, Rank.seven)],
        board: _royal,
        toCall: 300,
        opponents: 5)!;
    expect(fold.answer, 3);
    expect(fold.equityPercent, lessThan(fold.potOddsPercent!));
  });

  test('seeded choices are distinct, nearby and reproducible', () {
    for (final kind in PokerPulseKind.values) {
      for (final board in [_flop, _royal]) {
        final pulse = _question(kind, board: board)!;
        expect(pulse.choices, hasLength(4));
        expect(pulse.choices.toSet(), hasLength(4));
        expect(pulse.choices, contains(pulse.answer));
        final repeat = _question(kind, board: board)!;
        expect((pulse.answer, pulse.suit, pulse.rank),
            (repeat.answer, repeat.suit, repeat.rank));
        expect(pulse.choices, repeat.choices);
        if (kind == PokerPulseKind.potOdds ||
            kind == PokerPulseKind.winChance) {
          final sorted = pulse.choices.toList()..sort();
          expect(sorted.every((value) => (value - pulse.answer).abs() <= 15),
              isTrue);
          for (var i = 1; i < sorted.length; i++) {
            expect(sorted[i] - sorted[i - 1], greaterThanOrEqualTo(5));
          }
        }
      }
    }
  });

  test(
      'scheduler waits for a live flop/turn turn and rewards only correct answers',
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
        if (reward.correct) {
          pendingBonus = reward.chips;
          table.awardHeroBonus(reward.chips);
        }
      }
      if (view.complete) {
        if (!table.canDeal) table.rebuyBusted();
        final before = view.seats.first.stack;
        table.deal();
        if (pendingBonus > 0) {
          final hero = table.view.seats.first;
          expect(hero.stack + hero.hand!.contribution, before + pendingBonus);
          pendingBonus = 0;
        }
      } else {
        final turn = table.turn();
        if (view.heroTurn) {
          table.actHero(
              turn,
              view.legal!.canCheck
                  ? const PlayerAction.check()
                  : const PlayerAction.call(),
              analyzeBotTableHero(turn, iterations: 1));
        } else {
          table.applyBotMove(decideBotTableTurn(turn));
        }
      }
    }
    expect(offers, 2);
    expect(pulses.bonus, 35);
    expect(pendingBonus, 0);
  });
}
