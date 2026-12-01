import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('grid notation follows pairs, suited and offsuit matrix orientation',
      () {
    expect(HandRange.notationForCell(0), 'AA');
    expect(HandRange.notationForCell(1), 'AKs');
    expect(HandRange.notationForCell(13), 'AKo');
    expect(HandRange.notationForCell(168), '22');
    expect(
      {
        for (var cell = 0; cell < 169; cell++)
          HandRange.parse(HandRange.notationForCell(cell)).cells.single,
      },
      hasLength(169),
    );
  });

  test('overlap weights combos rather than cells and ignores true negatives',
      () {
    final puzzle = RangePuzzle.forStage(RangeStage.earlyOpen);
    final empty = puzzle.grade(HandRange.fromCells([]));
    final review = puzzle.grade(HandRange.parse('AA, AKs, AKo, 22, 72o'));
    expect(review.matchedCombos, 22);
    expect(review.missedCombos, empty.missedCombos - 22);
    expect(review.extraCombos, 18);
    expect(review.overlap, 22 / (empty.missedCombos + 18));
    expect(review.stars, 1);
    expect(puzzle.grade(HandRange.fromCells(empty.missed)).stars, 3);
    expect(
        puzzle.grade(HandRange.fromCells(List.generate(169, (i) => i))).stars,
        1);
  });

  test('flop blockers affect combo weight without changing matrix labels', () {
    final puzzle = RangePuzzle.forStage(RangeStage.bigBlindCheckRaise);
    final review = puzzle.grade(HandRange.parse('QQ, Q8s, 65s, AKo'));
    expect(puzzle.seats, 6);
    expect(puzzle.board, hasLength(3));
    expect(review.matchedCombos, 3 + 2 + 4);
    expect(review.extraCombos, 12);
    expect(review.matched.map(HandRange.notationForCell),
        containsAll(['QQ', 'Q8s', '65s']));
  });

  test('all authored puzzles have a nonempty grading target', () {
    for (final stage in RangeStage.values) {
      final puzzle = RangePuzzle.forStage(stage);
      final empty = puzzle.grade(HandRange.fromCells([]));
      expect(empty.missedCombos, greaterThan(0));
      final perfect = puzzle.grade(HandRange.fromCells(empty.missed));
      expect(perfect.overlap, 1);
      expect(perfect.stars, 3);
    }
  });
}
