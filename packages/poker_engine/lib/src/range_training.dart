import 'cards.dart';
import 'hand_range.dart';

enum RangeStage {
  earlyOpen,
  buttonOpen,
  smallBlindThreeBet,
  bigBlindCheckRaise
}

final class RangePuzzle {
  RangePuzzle._(this.stage, this.seats, String notation,
      [this.board = const []])
      : _target = HandRange.parse(notation);

  factory RangePuzzle.forStage(RangeStage stage) => _catalog[stage]!;

  static final _catalog = {
    RangeStage.earlyOpen: RangePuzzle._(
      RangeStage.earlyOpen,
      9,
      '88+, A9s+, KTs+, QTs+, JTs, AJo+, KQo',
    ),
    RangeStage.buttonOpen: RangePuzzle._(
      RangeStage.buttonOpen,
      6,
      '22+, A2s+, K6s+, Q8s+, J8s+, T8s+, 98s, 87s, 76s, A8o+, KTo+, QTo+, JTo',
    ),
    RangeStage.smallBlindThreeBet: RangePuzzle._(
      RangeStage.smallBlindThreeBet,
      6,
      'TT+, AJs+, KQs, A5s, A4s, AQo+',
    ),
    RangeStage.bigBlindCheckRaise: RangePuzzle._(
      RangeStage.bigBlindCheckRaise,
      6,
      'QQ, 88, 77, Q8s, Q7s, 87s, T9s, 96s, 65s',
      const [
        Card(Suit.spades, Rank.queen),
        Card(Suit.hearts, Rank.eight),
        Card(Suit.clubs, Rank.seven),
      ],
    ),
  };

  final RangeStage stage;
  final int seats;
  final List<Card> board;
  final HandRange _target;

  late final List<int> _liveCombinations = _countLiveCombinations();

  List<int> _countLiveCombinations() {
    if (board.isEmpty) {
      return List.generate(169, HandRange.combinationsForCell);
    }
    final counts = List.filled(169, 0);
    final available =
        Card.standardDeck.where((card) => !board.contains(card)).toList();
    for (var i = 0; i < available.length; i++) {
      for (var j = i + 1; j < available.length; j++) {
        counts[HandRange.cellFor(available[i], available[j])]++;
      }
    }
    return counts;
  }

  int _combos(Set<int> cells) =>
      cells.fold(0, (total, cell) => total + _liveCombinations[cell]);

  RangeReview grade(HandRange selected) {
    final matched = selected.cells.intersection(_target.cells);
    final missed = _target.cells.difference(selected.cells);
    final extra = selected.cells.difference(_target.cells);
    return RangeReview._(
      matched: matched,
      missed: missed,
      extra: extra,
      matchedCombos: _combos(matched),
      missedCombos: _combos(missed),
      extraCombos: _combos(extra),
    );
  }
}

final class RangeReview {
  RangeReview._({
    required Set<int> matched,
    required Set<int> missed,
    required Set<int> extra,
    required this.matchedCombos,
    required this.missedCombos,
    required this.extraCombos,
  })  : matched = Set.unmodifiable(matched),
        missed = Set.unmodifiable(missed),
        extra = Set.unmodifiable(extra);

  final Set<int> matched;
  final Set<int> missed;
  final Set<int> extra;
  final int matchedCombos;
  final int missedCombos;
  final int extraCombos;

  double get overlap =>
      matchedCombos / (matchedCombos + missedCombos + extraCombos);
  int get stars => overlap >= .8 ? 3 : (overlap >= .5 ? 2 : 1);
}
