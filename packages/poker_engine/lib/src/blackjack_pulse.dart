import 'dart:math';

import 'blackjack.dart';

enum BlackjackPulseKind { acesPlayed, tensPlayed, tensLeft, running, trueCount }

final class BlackjackPulse {
  BlackjackPulse._(
      this.kind, this.answer, List<int> choices, BlackjackShoe shoe)
      : choices = List.unmodifiable(choices),
        remainingDecks = shoe.remainingDecks,
        remainingCards = shoe.remaining,
        acesLeft = shoe.deckCount * 4 - shoe.acesExposed;

  final BlackjackPulseKind kind;
  final int answer;
  final List<int> choices;
  final double remainingDecks;
  final int remainingCards;
  final int acesLeft;
}

typedef BlackjackPulseReward = ({
  bool correct,
  int streak,
  int multiplier,
  int speedBonus,
  int chips,
});

final class BlackjackPulseSession {
  BlackjackPulseSession({int? seed}) : _random = Random(seed) {
    _schedule();
  }

  final Random _random;
  late int _handsUntilPulse;
  int _streak = 0;
  BlackjackPulse? _pending;
  BlackjackPulseReward? _lastReward;

  int get streak => _streak;
  int get multiplier => _streak >= 3 ? 2 : 1;
  BlackjackPulse? get pending => _pending;
  BlackjackPulseReward? get lastReward => _lastReward;

  void _schedule() => _handsUntilPulse = 2 + _random.nextInt(3);

  BlackjackPulse? handCompleted(BlackjackShoe shoe) {
    if (_pending != null) throw StateError('Answer the pending pulse first.');
    if (--_handsUntilPulse > 0) return null;
    _schedule();
    return _pending = _question(shoe);
  }

  BlackjackPulse? _question(BlackjackShoe shoe) {
    final seen = shoe.dealtCards;
    final left = shoe.remaining;
    final aces = shoe.deckCount * 4;
    final tens = shoe.deckCount * 16;
    final countLimit = min(shoe.deckCount * 20, min(seen, left));
    final kinds = shoe.deckCount == 1
        ? [
            BlackjackPulseKind.acesPlayed,
            BlackjackPulseKind.tensPlayed,
            BlackjackPulseKind.tensLeft,
            BlackjackPulseKind.running,
          ]
        : [BlackjackPulseKind.running, BlackjackPulseKind.trueCount];
    kinds.shuffle(_random);
    for (final kind in kinds) {
      if (kind == BlackjackPulseKind.trueCount && left == 0) continue;
      final (answer, low, high) = switch (kind) {
        BlackjackPulseKind.acesPlayed => (
            shoe.acesExposed,
            max(0, aces - left),
            min(aces, seen)
          ),
        BlackjackPulseKind.tensPlayed => (
            shoe.tenValuesExposed,
            max(0, tens - left),
            min(tens, seen)
          ),
        BlackjackPulseKind.tensLeft => (
            tens - shoe.tenValuesExposed,
            max(0, tens - seen),
            min(tens, left)
          ),
        BlackjackPulseKind.running => (
            shoe.runningCount,
            -countLimit,
            countLimit
          ),
        BlackjackPulseKind.trueCount => (
            shoe.trueCount.round(),
            -(countLimit / shoe.remainingDecks).round(),
            (countLimit / shoe.remainingDecks).round(),
          ),
      };
      final possible = kind == BlackjackPulseKind.trueCount
          ? {
              for (var n = -countLimit; n <= countLimit; n++)
                (n / shoe.remainingDecks).round(),
            }
          : {for (var n = low; n <= high; n++) n};
      final nearby = possible
          .where((n) => n != answer && (n - answer).abs() <= 3)
          .toList()
        ..shuffle(_random);
      if (nearby.length < 3) continue;
      final choices = [answer, ...nearby.take(3)]..shuffle(_random);
      return BlackjackPulse._(kind, answer, choices, shoe);
    }
    return null;
  }

  BlackjackPulseReward answer(int choice, Duration elapsed) {
    final pulse = _pending;
    if (pulse == null) throw StateError('No pending pulse.');
    if (!pulse.choices.contains(choice)) {
      throw ArgumentError.value(choice, 'choice');
    }
    if (elapsed.isNegative) throw ArgumentError.value(elapsed, 'elapsed');
    _pending = null;
    final correct = choice == pulse.answer;
    _streak = correct ? _streak + 1 : 0;
    final speedBonus =
        correct && elapsed <= const Duration(seconds: 6) ? 100 : 0;
    return _lastReward = (
      correct: correct,
      streak: streak,
      multiplier: multiplier,
      speedBonus: speedBonus,
      chips: correct ? 100 * multiplier + speedBonus : 0,
    );
  }
}
