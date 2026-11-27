import 'dart:math';

import 'cards.dart';
import 'hand_evaluator.dart';
import 'odds.dart';

enum EquityStage { outs, ruleOfTwoAndFour, comboDraws, dirtyOuts }

enum EquityQuestion { outsCount, hitNext, hitByRiver, equityVsKnown }

enum DrawKind { straight, flush, straightOrFlush }

enum DrawGroup { straight, flush, both }

enum PuzzleGrade {
  c,
  b,
  a,
  s;

  int get stars => switch (this) {
        c => 1,
        b || a => 2,
        s => 3,
      };
  bool get losesHeart => this == c;
}

final class DrawOut {
  const DrawOut._(this.card, this.group, this.dirty);
  final Card card;
  final DrawGroup group;
  final bool dirty;
}

final class EquityExplanation {
  EquityExplanation._({
    required List<DrawOut> outs,
    required this.unseen,
    required this.draws,
    required this.outCount,
    required this.ruleEstimate,
    required this.showdown,
  }) : outs = List.unmodifiable(outs);

  final List<DrawOut> outs;
  final int unseen;
  final int draws;
  final int outCount;
  final double ruleEstimate;
  final EquityResult? showdown;

  int get dirtyCount => outs.where((out) => out.dirty).length;
  int countIn(DrawGroup group) =>
      outs.where((out) => out.group == group).length;
}

final class EquityPuzzle {
  EquityPuzzle({
    required this.stage,
    required this.question,
    required this.draw,
    required List<Card> hero,
    required List<Card> board,
    List<Card>? opponent,
    this.cleanOnly = false,
  })  : hero = List.unmodifiable(hero),
        board = List.unmodifiable(board),
        opponent = opponent == null ? null : List.unmodifiable(opponent) {
    RangeError.checkValueInInterval(board.length, 3, 4, 'board.length');
    if (hero.length != 2 || (opponent != null && opponent.length != 2)) {
      throw ArgumentError('Each hand must have two hole cards.');
    }
    if ((cleanOnly || question == EquityQuestion.equityVsKnown) &&
        opponent == null) {
      throw ArgumentError('A known opponent is required.');
    }
    final known = [...hero, ...board, ...?opponent];
    if (known.toSet().length != known.length) {
      throw ArgumentError('Known cards must be distinct.');
    }

    final before = _drawRanks([...hero, ...board]);
    final outs = <DrawOut>[];
    for (final card
        in Card.standardDeck.where((card) => !known.contains(card))) {
      final nextBoard = [...board, card];
      final best = scoreDisjointHands(hero, nextBoard);
      if (nextBoard.length == 5 &&
          best == scoreDisjointHands(const [], nextBoard)) continue;
      final community = _drawRanks(nextBoard);
      final made = _drawRanks([...hero, ...nextBoard]);
      final straight = before.straight == 0 &&
          made.straight > community.straight &&
          draw != DrawKind.flush;
      final flush = before.flush == 0 &&
          made.flush > community.flush &&
          draw != DrawKind.straight;
      if (!straight && !flush) continue;
      final group = straight && flush
          ? DrawGroup.both
          : straight
              ? DrawGroup.straight
              : DrawGroup.flush;
      final dirty =
          opponent != null && scoreDisjointHands(opponent, nextBoard) >= best;
      outs.add(DrawOut._(card, group, dirty));
    }
    final unseen = 52 - known.length;
    final draws = switch (question) {
      EquityQuestion.outsCount || EquityQuestion.hitNext => 1,
      EquityQuestion.hitByRiver ||
      EquityQuestion.equityVsKnown =>
        5 - board.length,
    };
    final outCount =
        cleanOnly ? outs.where((out) => !out.dirty).length : outs.length;
    final showdown = question == EquityQuestion.equityVsKnown
        ? EquityCalculator.exact(
            hero: hero, board: board, opponents: [opponent!])
        : null;
    explanation = EquityExplanation._(
      outs: outs,
      unseen: unseen,
      draws: draws,
      outCount: outCount,
      ruleEstimate: PokerOdds.ruleOfTwoAndFour(outCount, cardsToCome: draws),
      showdown: showdown,
    );
    exactAnswer = switch (question) {
      EquityQuestion.outsCount => outCount.toDouble(),
      EquityQuestion.equityVsKnown => 100 * showdown!.equity,
      _ => 100 * PokerOdds.hitProbability(outCount, unseen, draws: draws),
    };
  }

  final EquityStage stage;
  final EquityQuestion question;
  final DrawKind draw;
  final List<Card> hero;
  final List<Card> board;
  final List<Card>? opponent;
  final bool cleanOnly;
  late final EquityExplanation explanation;

  /// An integer out count or a percentage on the 0–100 scale.
  late final double exactAnswer;

  PuzzleGrade grade(double guess) {
    final isOuts = question == EquityQuestion.outsCount;
    final maximum = isOuts ? explanation.unseen : 100;
    if (!guess.isFinite ||
        guess < 0 ||
        guess > maximum ||
        (isOuts && guess != guess.roundToDouble())) {
      throw ArgumentError.value(guess, 'guess');
    }
    final error = (guess - exactAnswer).abs();
    if (isOuts) {
      return error == 0
          ? PuzzleGrade.s
          : error <= 1
              ? PuzzleGrade.a
              : PuzzleGrade.c;
    }
    return error <= 3
        ? PuzzleGrade.s
        : error <= 6
            ? PuzzleGrade.a
            : error <= 10
                ? PuzzleGrade.b
                : PuzzleGrade.c;
  }
}

({int straight, int flush}) _drawRanks(List<Card> cards) {
  final suitMasks = List<int>.filled(4, 0);
  final suitCounts = List<int>.filled(4, 0);
  var ranks = 0;
  for (final card in cards) {
    suitCounts[card.suit.index]++;
    suitMasks[card.suit.index] |= 1 << card.rank.value;
    ranks |= 1 << card.rank.value;
  }
  var flush = 0;
  for (var i = 0; i < suitCounts.length; i++) {
    if (suitCounts[i] < 5) continue;
    flush = suitMasks[i];
    for (var extra = suitCounts[i] - 5; extra > 0; extra--) {
      flush &= flush - 1;
    }
  }
  ranks |= (ranks >> 13) & 2;
  for (var high = Rank.ace.value; high >= 5; high--) {
    if ((ranks >> (high - 4)) & 31 == 31) return (straight: high, flush: flush);
  }
  return (straight: 0, flush: flush);
}

final class PuzzleAnswer {
  const PuzzleAnswer(this.guess, this.grade);
  final double guess;
  final PuzzleGrade grade;
}

final class EquityTrainingSession {
  EquityTrainingSession(List<EquityPuzzle> puzzles)
      : puzzles = List.unmodifiable(puzzles) {
    if (puzzles.length != questionCount ||
        puzzles.any((puzzle) => puzzle.stage != puzzles.first.stage)) {
      throw ArgumentError('A stage requires ten puzzles from the same lesson.');
    }
  }

  static const questionCount = 10;
  final List<EquityPuzzle> puzzles;
  final List<PuzzleAnswer> _answers = [];
  bool get complete => _answers.length == puzzles.length;
  List<PuzzleAnswer> get answers => List.unmodifiable(_answers);

  PuzzleAnswer submit(double guess) {
    if (complete) throw StateError('The stage is complete.');
    final answer = PuzzleAnswer(guess, puzzles[_answers.length].grade(guess));
    _answers.add(answer);
    return answer;
  }

  PuzzleGrade? get result {
    if (!complete) return null;
    final total = _answers.fold(0, (sum, answer) => sum + answer.grade.index);
    return total >= 27
        ? PuzzleGrade.s
        : total >= 20
            ? PuzzleGrade.a
            : total >= 10
                ? PuzzleGrade.b
                : PuzzleGrade.c;
  }
}

abstract final class EquityPuzzleCatalog {
  static EquityPuzzle daily(EquityStage stage, int seed) {
    final lessons = _recipes[stage]!;
    final recipe = lessons[seed % lessons.length];
    final order = _suitOrders[(seed ~/ lessons.length) % _suitOrders.length];
    return recipe.build(stage, order);
  }

  static List<EquityPuzzle> generate(EquityStage stage,
      {int? seed, Iterable<EquityPuzzle> curated = const []}) {
    final random = Random(seed);
    final lessons = _recipes[stage]!.toList()..shuffle(random);
    final puzzles = curated.toList();
    if (puzzles.length > EquityTrainingSession.questionCount ||
        puzzles.any((puzzle) => puzzle.stage != stage)) {
      throw ArgumentError(
          'Curated puzzles must fit and belong to the requested stage.');
    }
    final seen = puzzles.map(_signature).toSet();
    final permutations = [
      for (final _ in lessons) _suitOrders.toList()..shuffle(random),
    ];
    for (var i = 0; puzzles.length < EquityTrainingSession.questionCount; i++) {
      final index = i % lessons.length;
      final recipe = lessons[index];
      final order = permutations[index].removeLast();
      final puzzle = recipe.build(stage, order);
      if (seen.add(_signature(puzzle))) puzzles.add(puzzle);
    }
    return List.unmodifiable(puzzles);
  }

  static String _signature(EquityPuzzle puzzle) {
    String ids(List<Card> cards) =>
        (cards.map((card) => card.id).toList()..sort()).join(',');
    return '${puzzle.question.index}/${puzzle.draw.index}/${puzzle.cleanOnly}/'
        '${ids(puzzle.hero)}/${ids(puzzle.board)}/${ids(puzzle.opponent ?? const [])}';
  }
}

final _suitOrders = [
  for (final a in Suit.values)
    for (final b in Suit.values)
      for (final c in Suit.values)
        for (final d in Suit.values)
          if ({a, b, c, d}.length == 4) [a, b, c, d],
];

final class _Recipe {
  const _Recipe(this.hero, this.board, this.question, this.draw,
      {this.opponent, this.cleanOnly = false});
  final String hero, board;
  final String? opponent;
  final EquityQuestion question;
  final DrawKind draw;
  final bool cleanOnly;

  EquityPuzzle build(EquityStage stage, List<Suit> suits) {
    List<Card> decode(String text) => text
        .split(' ')
        .map((code) => Card(suits['shdc'.indexOf(code[1])],
            Rank.values['23456789TJQKA'.indexOf(code[0])]))
        .toList();
    return EquityPuzzle(
        stage: stage,
        question: question,
        draw: draw,
        hero: decode(hero),
        board: decode(board),
        cleanOnly: cleanOnly,
        opponent: opponent == null ? null : decode(opponent!));
  }
}

const _next = EquityQuestion.hitNext;
const _river = EquityQuestion.hitByRiver;
const _outs = EquityQuestion.outsCount;
const _equity = EquityQuestion.equityVsKnown;
const _straight = DrawKind.straight;
const _flush = DrawKind.flush;
const _combo = DrawKind.straightOrFlush;

const _recipes = <EquityStage, List<_Recipe>>{
  EquityStage.outs: [
    _Recipe('Ah Jh', 'Kh 8h 2c', _outs, _flush),
    _Recipe('9s 8d', '7c 6h Kd', _outs, _straight),
    _Recipe('Qs Jd', 'Ac Th 5s', _outs, _straight),
    _Recipe('9d 7d', 'Kd Qc 2d 6h', _outs, _flush),
  ],
  EquityStage.ruleOfTwoAndFour: [
    _Recipe('Ah Jh', 'Kh 8h 2c', _river, _flush),
    _Recipe('9s 8d', '7c 6h Kd', _river, _straight),
    _Recipe('Qs Jd', 'Ac Th 5s 2h', _next, _straight),
    _Recipe('9d 7d', 'Kd Qc 2d 6h', _next, _flush),
  ],
  EquityStage.comboDraws: [
    _Recipe('Ah Jh', 'Kh 8h 2c', _next, _flush),
    _Recipe('9h 8h', '7h 6h Kd', _outs, _combo),
    _Recipe('Jh Th', 'Qh 9s 3h', _river, _combo),
    _Recipe('5s 4s', '3s 6d Ks 9c', _next, _combo),
  ],
  EquityStage.dirtyOuts: [
    _Recipe('Ah Jh', 'Kh 8h 2c', _outs, _flush,
        opponent: 'Kc 2s', cleanOnly: true),
    _Recipe('9h 8h', '7h 6h Kd', _equity, _combo, opponent: 'Kc Ks'),
    _Recipe('Qs Jd', 'Ac Th 5s 2h', _equity, _straight, opponent: 'Ad 7c'),
    _Recipe('5s 4s', '3s 6d Ks 9c', _next, _combo,
        opponent: 'As 8s', cleanOnly: true),
  ],
};
