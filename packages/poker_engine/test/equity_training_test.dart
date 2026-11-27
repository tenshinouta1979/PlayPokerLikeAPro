import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('daily recipe and suit selection are stable for published seeds', () {
    final first = EquityPuzzleCatalog.daily(EquityStage.outs, 0);
    expect(first.hero, _cards('Ah Jh'));
    expect(first.board, _cards('Kh 8h 2c'));
    expect(first.exactAnswer, 9);
    final next = EquityPuzzleCatalog.daily(EquityStage.outs, 1);
    expect(next.hero, _cards('9s 8d'));
    expect(next.exactAnswer, 8);
  });

  test('A♥ J♥ has nine flush outs: 9/47 on the flop and 9/46 on the turn', () {
    final flop = _flush(EquityQuestion.hitNext);
    expect(flop.explanation.unseen, 47);
    expect(flop.explanation.countIn(DrawGroup.flush), 9);
    expect(flop.explanation.outs.every((out) => out.card.suit == Suit.hearts),
        isTrue);
    expect(flop.exactAnswer, closeTo(19.14893617, 1e-8));
    expect(flop.explanation.ruleEstimate, closeTo(.18, 1e-10));
    final turn = _flush(EquityQuestion.hitNext, turn: true);
    expect(turn.explanation.unseen, 46);
    expect(turn.exactAnswer, closeTo(100 * 9 / 46, 1e-10));
    final river = _flush(EquityQuestion.hitByRiver);
    expect(river.explanation.draws, 2);
    expect(river.exactAnswer, closeTo(100 * (1 - 38 / 47 * 37 / 46), 1e-10));
    expect(river.explanation.ruleEstimate, closeTo(.36, 1e-10));
  });

  test('combo draws count shared straight and flush outs just once', () {
    final puzzle = EquityPuzzle(
      stage: EquityStage.comboDraws,
      question: EquityQuestion.outsCount,
      draw: DrawKind.straightOrFlush,
      hero: _cards('9h 8h'),
      board: _cards('7h 6h Kd'),
    );
    expect(puzzle.exactAnswer, 15);
    expect(puzzle.explanation.countIn(DrawGroup.both), 2);
    expect(puzzle.explanation.countIn(DrawGroup.straight), 6);
    expect(puzzle.explanation.countIn(DrawGroup.flush), 7);
  });

  test('turn straight puzzles ignore a river that only completes the board',
      () {
    EquityPuzzle puzzle(String hero) => EquityPuzzle(
          stage: EquityStage.comboDraws,
          question: EquityQuestion.outsCount,
          draw: DrawKind.straight,
          hero: _cards(hero),
          board: _cards('5s 6d 7c 8h'),
        );
    final boardOnly = puzzle('Ac Kd');
    expect(boardOnly.explanation.outs, isEmpty);
    expect(boardOnly.exactAnswer, 0);
    final higherStraight = puzzle('Th Ac');
    expect(higherStraight.explanation.outs.map((out) => out.card),
        unorderedEquals(_cards('9s 9h 9d 9c')));
  });

  test('turn flush puzzles ignore board flushes and already-made flushes', () {
    EquityPuzzle puzzle(String hero, String board) => EquityPuzzle(
          stage: EquityStage.comboDraws,
          question: EquityQuestion.outsCount,
          draw: DrawKind.flush,
          hero: _cards(hero),
          board: _cards(board),
        );
    expect(puzzle('As Kc', 'Ah Kh 8h 4h').exactAnswer, 0);
    expect(puzzle('Jh Kc', 'Ah Kh 8h 4h').exactAnswer, 0);
    expect(puzzle('Jh Kc', 'Ah Kh 8h 4s').exactAnswer, 9);
  });

  test('a known opponent blocks unseen cards and can turn an out dirty', () {
    final puzzle = EquityPuzzle(
      stage: EquityStage.dirtyOuts,
      question: EquityQuestion.outsCount,
      draw: DrawKind.flush,
      hero: _cards('Ah Jh'),
      board: _cards('Kh 8h 2c'),
      opponent: _cards('Kc 2s'),
      cleanOnly: true,
    );
    expect(puzzle.explanation.unseen, 45);
    expect(puzzle.explanation.outs, hasLength(9));
    expect(puzzle.explanation.outs.where((out) => out.dirty).single.card,
        _cards('2h').single);
    expect(puzzle.exactAnswer, 8);
  });

  test('known-opponent equity uses exact runouts rather than counting outs',
      () {
    final puzzle = EquityPuzzle(
      stage: EquityStage.dirtyOuts,
      question: EquityQuestion.equityVsKnown,
      draw: DrawKind.straight,
      hero: _cards('As Ad'),
      board: _cards('2c 3d 4h 8s'),
      opponent: _cards('Ks Kd'),
    );
    expect(puzzle.explanation.showdown!.trials, 44);
    expect(puzzle.explanation.showdown!.wins, 42);
    expect(puzzle.exactAnswer, closeTo(100 * 42 / 44, 1e-10));
  });

  test(
      'catalog generates ten reproducible questions per stage and accepts curated ones',
      () {
    for (final stage in EquityStage.values) {
      final a = EquityPuzzleCatalog.generate(stage, seed: 8);
      final b = EquityPuzzleCatalog.generate(stage, seed: 8);
      expect(a, hasLength(10));
      expect(a.map((puzzle) => puzzle.exactAnswer),
          b.map((puzzle) => puzzle.exactAnswer));
      expect(a.map((puzzle) => puzzle.hero), b.map((puzzle) => puzzle.hero));
      expect(
          a.every((puzzle) =>
              puzzle.stage == stage && puzzle.explanation.outCount > 0),
          isTrue);
    }
    final curated = _flush(EquityQuestion.hitNext);
    final list = EquityPuzzleCatalog.generate(EquityStage.comboDraws,
        seed: 9, curated: [curated]);
    expect(list.first, same(curated));
    expect(list, hasLength(10));
    expect(
        () =>
            EquityPuzzleCatalog.generate(EquityStage.outs, curated: [curated]),
        throwsArgumentError);
  });

  test('grades distinguish percentage points from exact or one-away outs', () {
    final probability = _flush(EquityQuestion.hitNext);
    final correct = probability.exactAnswer;
    expect(probability.grade(correct + 3), PuzzleGrade.s);
    expect(probability.grade(correct - 3.1), PuzzleGrade.a);
    expect(probability.grade(correct + 6.1), PuzzleGrade.b);
    expect(probability.grade(correct + 10.1), PuzzleGrade.c);
    final outs = _flush(EquityQuestion.outsCount);
    expect(outs.grade(9), PuzzleGrade.s);
    expect(outs.grade(8), PuzzleGrade.a);
    expect(outs.grade(11), PuzzleGrade.c);
    expect(() => outs.grade(9.1), throwsArgumentError);
    final session = EquityTrainingSession(List.filled(10, probability));
    for (var i = 0; i < 10; i++) {
      session.submit(i == 9 ? 100 : correct);
    }
    expect(session.answers.last.grade.losesHeart, isTrue);
    expect(session.result, PuzzleGrade.s);
    expect(session.result!.stars, 3);
    expect(() => session.submit(correct), throwsStateError);
  });
}

EquityPuzzle _flush(EquityQuestion question, {bool turn = false}) =>
    EquityPuzzle(
      stage: EquityStage.comboDraws,
      question: question,
      draw: DrawKind.flush,
      hero: _cards('Ah Jh'),
      board: _cards(turn ? 'Kh 8h 2c 4d' : 'Kh 8h 2c'),
    );

List<Card> _cards(String codes) => codes
    .split(' ')
    .map((code) => Card(
          Suit.values['shdc'.indexOf(code[1])],
          Rank.values['23456789TJQKA'.indexOf(code[0])],
        ))
    .toList();
