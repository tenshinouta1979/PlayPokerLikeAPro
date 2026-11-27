import 'dart:math';

import 'cards.dart';

final class CardTarget {
  const CardTarget.rank(Rank value)
      : rank = value,
        minimumRank = null,
        suit = null;
  const CardTarget.suit(Suit value)
      : rank = null,
        minimumRank = null,
        suit = value;
  const CardTarget.atLeastRank(Rank value)
      : rank = null,
        minimumRank = value,
        suit = null;
  final Rank? rank;
  final Rank? minimumRank;
  final Suit? suit;
  bool matches(Card card) {
    final minimum = minimumRank;
    return rank == card.rank ||
        suit == card.suit ||
        (minimum != null && card.rank.index >= minimum.index);
  }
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
    final cards = stage.cards;
    final unseen = _unseen(visible, cards);
    final candidates =
        <({CardTarget target, int answer, int maximum, Set<int> nearby})>[];
    for (final target in [
      ..._exactTargets(cards),
      for (final rank in Rank.values)
        if (rank != Rank.two && rank != Rank.ace) CardTarget.atLeastRank(rank),
    ]) {
      final matches = cards.where(target.matches).length;
      final maximum = min(unseen.length, matches);
      if (matches == cards.length || maximum < 3) continue;
      final answer = unseen.where(target.matches).length;
      final nearby = {
        for (final delta in [-2, -1, 1, 2]) (answer + delta).clamp(0, maximum),
      }..remove(answer);
      candidates.add(
          (target: target, answer: answer, maximum: maximum, nearby: nearby));
    }
    if (candidates.isEmpty)
      throw StateError('Not enough plausible count choices.');
    final preferred =
        candidates.where((candidate) => candidate.nearby.length >= 3).toList();
    final pool = preferred.isEmpty ? candidates : preferred;
    final (:target, :answer, :maximum, :nearby) =
        pool[_random.nextInt(pool.length)];
    final distractors = nearby.toList()..shuffle(_random);
    for (var distance = 3; distractors.length < 3; distance++) {
      if (answer - distance >= 0) distractors.add(answer - distance);
      if (answer + distance <= maximum) distractors.add(answer + distance);
    }
    final choices = [answer, ...distractors.take(3)]..shuffle(_random);
    return CountRemainingQuiz._(target, answer, choices);
  }

  MostLikelyQuiz mostLikely(Iterable<Card> visible) =>
      mostLikelyOrNull(visible) ??
      (throw StateError('Not enough distinct likelihood choices.'));

  MostLikelyQuiz? mostLikelyOrNull(Iterable<Card> visible,
      {int minChoices = 2}) {
    RangeError.checkValueInInterval(minChoices, 2, 4, 'minChoices');
    final cards = stage.cards;
    final unseen = _unseen(visible, cards);
    if (unseen.length < 2) return null;
    final counts = {
      for (final target in _exactTargets(cards))
        target: unseen.where(target.matches).length
    };
    final groups = [
      counts.keys.where((target) => target.rank != null),
      counts.keys.where((target) => target.suit != null),
    ];
    final candidates = <MostLikelyQuiz>[];
    for (final group in groups) {
      if (group.isEmpty) continue;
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

  List<CardTarget> _exactTargets(List<Card> cards) => [
        for (final rank in Rank.values)
          if (cards.any((card) => card.rank == rank)) CardTarget.rank(rank),
        for (final suit in Suit.values)
          if (cards.any((card) => card.suit == suit) &&
              cards.any((card) => card.suit != suit))
            CardTarget.suit(suit),
      ];

  List<Card> _unseen(Iterable<Card> visible, List<Card> cards) {
    final shown = visible.toSet();
    if (!shown.every(cards.contains)) {
      throw ArgumentError('Visible cards must belong to the stage.');
    }
    return cards.where((card) => !shown.contains(card)).toList();
  }
}
