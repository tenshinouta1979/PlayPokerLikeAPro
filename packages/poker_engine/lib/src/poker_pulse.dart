import 'dart:math';

import 'bot_table.dart';
import 'cards.dart';
import 'hand_evaluator.dart';
import 'holdem.dart';
import 'odds.dart';

enum PokerPulseKind {
  outs,
  potOdds,
  winChance,
  handStrength,
  cardsSeen,
  decision
}

const pokerFastAnswer = Duration(seconds: 6);
const pokerFastBonus = 10;
const _equityTrials = 320;

final class PokerPulse {
  PokerPulse._(this.kind, this.answer, List<int> choices,
      {this.suit, this.rank, this.equityPercent, this.potOddsPercent})
      : choices = List.unmodifiable(choices);

  final PokerPulseKind kind;
  final int answer;
  final List<int> choices;
  final Suit? suit;
  final Rank? rank;
  final int? equityPercent;
  final int? potOddsPercent;

  /// Takes only the player's visible cards and public betting state.
  static PokerPulse? generate(
    PokerPulseKind kind, {
    required List<Card> hero,
    required List<Card> board,
    required int pot,
    required int toCall,
    required int opponents,
    required int seed,
  }) {
    if (board.length != 3 && board.length != 4) return null;
    final random = Random(seed);
    final seen = [...hero, ...board];
    final requiredEquity = PokerOdds.potOdds(pot, toCall);
    final potOdds = (requiredEquity * 100).round();
    PokerPulse numeric(int value, int max,
            {int step = 1, Suit? suit, Rank? rank}) =>
        PokerPulse._(kind, value, _choices(value, max, step, random),
            suit: suit, rank: rank);
    EquityResult estimate() => EquityCalculator.monteCarlo(
          hero: hero,
          board: board,
          unknownOpponents: opponents,
          iterations: _equityTrials,
          seed: seed,
        );

    switch (kind) {
      case PokerPulseKind.outs:
        final result = OutsCalculator.calculate(hero: hero, board: board);
        return numeric(result.outs.length, result.unseen);
      case PokerPulseKind.potOdds:
        return toCall == 0 ? null : numeric(potOdds, 50, step: 5);
      case PokerPulseKind.winChance:
        return numeric((estimate().winProbability * 100).round(), 100, step: 5);
      case PokerPulseKind.handStrength:
        return numeric(HandEvaluator.evaluate(seen).category.index,
            HandCategory.values.length - 1);
      case PokerPulseKind.cardsSeen:
        if (random.nextBool()) {
          final suit = seen[random.nextInt(seen.length)].suit;
          return numeric(
              seen.where((card) => card.suit == suit).length, seen.length,
              suit: suit);
        }
        final rank = seen[random.nextInt(seen.length)].rank;
        return numeric(seen.where((card) => card.rank == rank).length, 4,
            rank: rank);
      case PokerPulseKind.decision:
        if (toCall == 0) return null;
        final equity = estimate().equity;
        final equityPercent = (equity * 100).round();
        if (equityPercent == potOdds) return null;
        return PokerPulse._(
          kind,
          equity >= requiredEquity ? 0 : 3,
          [0, 1, 2, 3]..shuffle(random),
          equityPercent: equityPercent,
          potOddsPercent: potOdds,
        );
    }
  }
}

List<int> _choices(int answer, int max, int step, Random random) {
  final nearby = [
    for (var offset = step; offset <= step * 3; offset += step)
      for (final value in [answer - offset, answer + offset])
        if (value >= 0 && value <= max) value,
  ]..shuffle(random);
  return [answer, ...nearby.take(3)]..shuffle(random);
}

typedef PokerPulseReward = ({bool correct, bool fast, int streak, int chips});

final class PokerPulseSession {
  PokerPulseSession({int? seed}) : _random = Random(seed) {
    _nextHand = _interval();
  }

  final Random _random;
  final _remaining = <PokerPulseKind>[];
  late int _nextHand;
  PokerPulse? _pending;
  int _streak = 0;
  int _bonus = 0;

  int get streak => _streak;
  int get bonus => _bonus;

  int _interval() => 2 + _random.nextInt(3);

  PokerPulse? atDecision(BotTableView view) {
    if (_pending != null ||
        view.number < _nextHand ||
        !view.heroTurn ||
        (view.street != BettingStreet.flop &&
            view.street != BettingStreet.turn)) {
      return null;
    }
    if (_remaining.isEmpty) {
      _remaining.addAll(PokerPulseKind.values);
      _remaining.shuffle(_random);
    }
    final hero = view.seats[BotTableSession.hero].hand!.holeCards;
    final opponents =
        view.seats.where((seat) => seat.hand?.folded == false).length - 1;
    final toCall = view.legal!.toCall;
    final candidates = [
      ..._remaining,
      ...PokerPulseKind.values.where((kind) => !_remaining.contains(kind)),
    ];
    for (final kind in candidates) {
      final pulse = PokerPulse.generate(
        kind,
        hero: hero,
        board: view.board,
        pot: view.pot,
        toCall: toCall,
        opponents: opponents,
        seed: _random.nextInt(1 << 31),
      );
      if (pulse == null) continue;
      _remaining.remove(kind);
      _nextHand = view.number + _interval();
      return _pending = pulse;
    }
    return null;
  }

  PokerPulseReward answer(int value, Duration elapsed) {
    final pulse = _pending;
    if (pulse == null) throw StateError('No Poker pulse is pending.');
    if (!pulse.choices.contains(value))
      throw ArgumentError.value(value, 'value');
    _pending = null;
    final correct = value == pulse.answer;
    final fast = correct && elapsed <= pokerFastAnswer;
    _streak = correct ? _streak + 1 : 0;
    final chips = correct
        ? 25 + (fast ? pokerFastBonus : 0) + min(_streak - 1, 4) * 10
        : 0;
    _bonus += chips;
    return (correct: correct, fast: fast, streak: _streak, chips: chips);
  }
}
