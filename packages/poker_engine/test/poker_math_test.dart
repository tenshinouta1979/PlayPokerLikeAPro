import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

List<Card> cards(String text) => text.split(' ').map((label) {
      return Card(
        Suit.values['shdc'.indexOf(label[1])],
        Rank.values['23456789TJQKA'.indexOf(label[0])],
      );
    }).toList();

void main() {
  test('evaluator orders all nine categories and selects the best of seven',
      () {
    final examples = [
      'As 9s 7d 5c 2h',
      'As Ad 7d 5c 2h',
      'As Ad 7d 7c 2h',
      'As Ad Ah 7c 2h',
      'As 2d 3h 4c 5h',
      'As Js 9s 6s 2s',
      'As Ad Ah 7c 7h',
      'As Ad Ah Ac 2h',
      'As Ks Qs Js Ts 2d 3c',
    ];
    final ranks =
        examples.map((text) => HandEvaluator.evaluate(cards(text))).toList();
    expect(ranks.map((rank) => rank.category), HandCategory.values);
    expect(ranks.map((rank) => rank.value).toList()..sort(),
        ranks.map((rank) => rank.value));
    expect(HandEvaluator.evaluate(cards('As Ad Ah 7c 7h 7s 2d')), ranks[6]);
    expect(HandEvaluator.evaluate(cards('As Js 9s 6s 2s 3s 4s')),
        HandEvaluator.evaluate(cards('As Js 9s 6s 4s')));
  });

  test('rank comparators distinguish wheels, kickers, and equal board hands',
      () {
    HandRank rank(String hand) => HandEvaluator.evaluate(cards(hand));
    expect(
        rank('As 2s 3h 4c 5d').compareTo(rank('2s 3h 4c 5d 6h')), lessThan(0));
    expect(rank('As Ad 7d 7c Kd Kh 2h'), rank('As Ad Kd Kh 7d'));
    expect(rank('As Ad 7d 5c 3h').compareTo(rank('As Ad 7d 5c 2h')),
        greaterThan(0));
    expect(rank('As Ks Qs Js Ts 3c 8d'), rank('As Ks Qs Js Ts 6d Jc'));
    expect(() => rank('As As Qs Js Ts'), throwsArgumentError);
  });

  test('flush outs, dead cards, and paired-board dirty outs', () {
    final hero = cards('Ah Jh');
    final flop = cards('Kh 8h 2c');
    final result = OutsCalculator.calculate(
        hero: hero, board: flop, targetCategory: HandCategory.flush);
    expect(result.outs, hasLength(9));
    expect(result.unseen, 47);
    expect(result.nextCardHitProbability, closeTo(9 / 47, 1e-12));
    expect(
        result.outs
            .singleWhere((out) => out.card == cards('2h').single)
            .reasons,
        contains(DirtyOutReason.pairedBoard));
    expect(result.cleanCount, 8);
    final known = OutsCalculator.calculate(
        hero: hero,
        board: flop,
        dead: cards('3h'),
        opponents: [cards('Kc 2s')],
        targetCategory: HandCategory.flush);
    expect(known.outs, hasLength(8));
    expect(known.unseen, 44);
    expect(
        known.outs.singleWhere((out) => out.card == cards('2h').single).reasons,
        contains(DirtyOutReason.opponentAheadOrTied));
  });

  test('outs exclude flop and turn rank groups made only by the board', () {
    final pocketEights = OutsCalculator.calculate(
        hero: cards('8d 8s'), board: cards('4s 9d 5d'));
    expect(pocketEights.outs.map((out) => out.card),
        unorderedEquals(cards('8h 8c')));
    expect(pocketEights.nextCardHitProbability, closeTo(2 / 47, 1e-12));

    final overcards = OutsCalculator.calculate(
        hero: cards('As Kd'), board: cards('9h 5s 2d'));
    expect(overcards.outs.map((out) => out.card),
        unorderedEquals(cards('Ah Ad Ac Ks Kh Kc')));

    final pairedTurn = OutsCalculator.calculate(
        hero: cards('Qs Jc'), board: cards('9s 9d 4h 2c'));
    expect(pairedTurn.outs.map((out) => out.card),
        unorderedEquals(cards('Qh Qd Qc Js Jh Jd')));
  });

  test('a board pair can still give hero a private full house', () {
    final result = OutsCalculator.calculate(
        hero: cards('8d 8s'), board: cards('8c 4s 9d'));
    expect(result.outs.map((out) => out.card),
        unorderedEquals(cards('8h 4h 4d 4c 9s 9h 9c')));
  });

  test(
      'exact equity removes opponent blockers and counts wins, ties and losses',
      () {
    final hero = cards('As Ad');
    final opp = cards('Ks Kd');
    final turn = cards('2c 3d 4h 8s');
    final result =
        EquityCalculator.exact(hero: hero, board: turn, opponents: [opp]);
    expect(result.trials, 44);
    expect(result.wins, 42);
    expect(result.losses, 2);
    expect(result.ties, 0);
    expect(result.equity, closeTo(42 / 44, 1e-12));
    final flop = EquityCalculator.exact(
        hero: hero, board: turn.take(3).toList(), opponents: [opp]);
    expect(flop.trials, 990);
    final chop = EquityCalculator.exact(
        hero: cards('2s 3s'),
        board: cards('As Ks Qs Js Ts'),
        opponents: [cards('2c 3c'), cards('2h 3h')]);
    expect(chop.trials, 1);
    expect(chop.ties, 1);
    expect(chop.winProbability, 0);
    expect(chop.equity, closeTo(1 / 3, 1e-12));
  });

  test('Monte Carlo is seeded and approximates reference known-hand equity',
      () {
    EquityResult simulate() => EquityCalculator.monteCarlo(
        hero: cards('As Ad'),
        board: cards('2c 3d 4h 8s'),
        knownOpponents: [cards('Ks Kd')],
        unknownOpponents: 0,
        seed: 92,
        iterations: 3000);
    final result = simulate();
    expect(result.equity, simulate().equity);
    expect(result.trials, 3000);
    expect(result.equity, closeTo(42 / 44, .02));
    final multiway = EquityCalculator.monteCarlo(
        hero: cards('2s 3s'),
        board: cards('As Ks Qs Js Ts'),
        knownOpponents: [cards('2c 3c')],
        unknownOpponents: 2,
        seed: 0,
        iterations: 50);
    expect(multiway.ties, 50);
    expect(multiway.equity, .25);
    expect(
        () => EquityCalculator.monteCarlo(
            hero: cards('As Ad'), board: const [], dead: cards('As')),
        throwsArgumentError);
  });

  test('pot odds and rule of two/four are separate from exact draw odds', () {
    expect(
        PokerOdds.requiredEquity(pot: 200, call: 100), closeTo(1 / 3, 1e-12));
    expect(PokerOdds.potOdds(0, 0), 0);
    expect(PokerOdds.ruleOfTwoAndFour(9, cardsToCome: 1), closeTo(.18, 1e-12));
    expect(PokerOdds.ruleOfTwoAndFour(9, cardsToCome: 2), closeTo(.36, 1e-12));
    expect(PokerOdds.hitProbability(9, 47, draws: 2),
        closeTo(1 - 38 / 47 * 37 / 46, 1e-12));
    expect(PokerOdds.hitProbability(0, 10, draws: 10), 0);
    expect(PokerOdds.hitProbability(10, 10, draws: 1), 1);
  });

  test('range expands plus tokens and round-trips an immutable 13x13 matrix',
      () {
    final range = HandRange.parse('TT+, AQs+, KJo');
    expect(range.toNotation(), 'TT+, AQs+, KJo');
    expect(range.combinationCount, 50);
    expect(range.cells, HandRange.parse(range.toNotation()).cells);
    expect(range.containsCell(0, 2), isTrue);
    expect(range.containsCell(2, 0), isFalse);
    expect(range.contains(cards('As Qh')[0], cards('As Qh')[1]), isFalse);
    expect(range.contains(cards('Kc Jd')[0], cards('Kc Jd')[1]), isTrue);
    expect(range.contains(cards('Kc Jc')[0], cards('Kc Jc')[1]), isFalse);
    expect(() => range.cells.add(12), throwsUnsupportedError);
    expect(() => HandRange.parse('QAs'), throwsFormatException);
  });
}
