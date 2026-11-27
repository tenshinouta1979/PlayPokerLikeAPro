import 'dart:math';

import 'cards.dart';

final class CardTarget {
  const CardTarget.rank(Rank value)
      : rank = value,
        suit = null;
  const CardTarget.suit(Suit value)
      : rank = null,
        suit = value;
  final Rank? rank;
  final Suit? suit;
  bool matches(Card card) => rank == card.rank || suit == card.suit;
}

sealed class CountingQuiz {
  int get answerIndex;
  int get choiceCount;
  CardTarget get reviewTarget;
}

final class CountRemainingQuiz extends CountingQuiz {
  CountRemainingQuiz._(this.target, this.answer, List<int> choices)
      : choices = List.unmodifiable(choices);
  final CardTarget target;
  final int answer;
  final List<int> choices;
  @override
  int get answerIndex => choices.indexOf(answer);
  @override
  int get choiceCount => choices.length;
  @override
  CardTarget get reviewTarget => target;
}

final class MostLikelyQuiz extends CountingQuiz {
  MostLikelyQuiz._(this.answer, List<CardTarget> choices, this.probability)
      : choices = List.unmodifiable(choices);
  final CardTarget answer;
  final List<CardTarget> choices;
  final double probability;
  @override
  int get answerIndex => choices.indexOf(answer);
  @override
  int get choiceCount => choices.length;
  @override
  CardTarget get reviewTarget => answer;
}

final class QuizGenerator {
  QuizGenerator(this.stage, {int? seed}) : _random = Random(seed) {
    final size = stage.cards.length;
    final earliest = (size * .4).ceil();
    triggerAt = earliest + _random.nextInt((size * .75).floor() - earliest + 1);
  }

  final CountingStage stage;
  final Random _random;
  late final int triggerAt;
  bool _triggered = false;

  bool shouldTrigger(int consumed) {
    RangeError.checkValueInInterval(
        consumed, 0, stage.cards.length, 'consumed');
    if (_triggered ||
        consumed < triggerAt ||
        consumed > (stage.cards.length * .75).floor()) {
      return false;
    }
    return _triggered = true;
  }

  CountRemainingQuiz countRemaining(Iterable<Card> visible) {
    final unseen = _unseen(visible);
    final candidates = <CountRemainingQuiz>[];
    for (final target in _targets) {
      final maximum =
          min(unseen.length, stage.cards.where(target.matches).length);
      final answer = unseen.where(target.matches).length;
      final nearby = {
        for (final delta in [-2, -1, 1, 2]) (answer + delta).clamp(0, maximum),
      }..remove(answer);
      if (maximum < 3) continue;
      final distractors = nearby.toList()..shuffle(_random);
      final wider = [
        for (var i = 0; i <= maximum; i++)
          if (i != answer && !nearby.contains(i)) i
      ]..shuffle(_random);
      final choices = ([
        answer,
        ...[...distractors, ...wider].take(3)
      ]..shuffle(_random));
      candidates.add(CountRemainingQuiz._(target, answer, choices));
    }
    if (candidates.isEmpty)
      throw StateError('Not enough plausible count choices.');
    return candidates[_random.nextInt(candidates.length)];
  }

  MostLikelyQuiz mostLikely(Iterable<Card> visible) =>
      mostLikelyOrNull(visible) ??
      (throw StateError('Not enough distinct likelihood choices.'));

  MostLikelyQuiz? mostLikelyOrNull(Iterable<Card> visible,
      {int minChoices = 2}) {
    RangeError.checkValueInInterval(minChoices, 2, 4, 'minChoices');
    final unseen = _unseen(visible);
    if (unseen.length < 2) return null;
    final counts = {
      for (final target in _targets) target: unseen.where(target.matches).length
    };
    final groups = [
      counts.keys.where((target) => target.rank != null),
      counts.keys.where((target) => target.suit != null),
    ];
    final candidates = <MostLikelyQuiz>[];
    for (final group in groups) {
      final largest = group.map((target) => counts[target]!).reduce(max);
      for (final target in group) {
        final count = counts[target]!;
        if (count == 0 || count != largest) continue;
        final lower = group.where((other) => counts[other]! < count).toList()
          ..shuffle(_random);
        if (lower.length < minChoices - 1) continue;
        final choices = [target, ...lower.take(3)]..shuffle(_random);
        final misses = unseen.length - count;
        final probability =
            1 - misses * (misses - 1) / (unseen.length * (unseen.length - 1));
        candidates.add(MostLikelyQuiz._(target, choices, probability));
      }
    }
    if (candidates.isEmpty) return null;
    final maxChoices =
        candidates.map((quiz) => quiz.choices.length).reduce(max);
    final best =
        candidates.where((quiz) => quiz.choices.length == maxChoices).toList();
    return best[_random.nextInt(best.length)];
  }

  List<CardTarget> get _targets => [
        for (final rank in Rank.values)
          if (stage.cards.any((card) => card.rank == rank))
            CardTarget.rank(rank),
        for (final suit in Suit.values)
          if (stage.cards.any((card) => card.suit == suit))
            CardTarget.suit(suit),
      ];

  List<Card> _unseen(Iterable<Card> visible) {
    final cards = stage.cards;
    final shown = visible.toSet();
    if (!shown.every(cards.contains)) {
      throw ArgumentError('Visible cards must belong to the stage.');
    }
    return cards.where((card) => !shown.contains(card)).toList();
  }
}
