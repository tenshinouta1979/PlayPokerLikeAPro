import 'dart:math';

import 'blackjack.dart';
import 'blackjack_bankroll.dart';
import 'blackjack_odds.dart';

const blackjackFastAnswer = Duration(seconds: 6);

enum BlackjackPulseKind {
  acesPlayed,
  tensPlayed,
  tensLeft,
  running,
  trueCount,
  bustChance,
  tenChance,
  betSize,
}

final class BlackjackPulse {
  BlackjackPulse._(
      this.kind, this.answer, List<int> choices, BlackjackShoe shoe,
      {this.playerTotal, this.scenarioCount})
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
  final int? playerTotal;
  final int? scenarioCount;
}

typedef BlackjackPulseReward = ({
  bool correct,
  int streak,
  int multiplier,
  int speedBonus,
  int chips,
});

final class BlackjackPulseSession {
  BlackjackPulseSession({int? seed, int initialStreak = 0})
      : _random = Random(seed),
        _streak = initialStreak {
    _schedule();
  }

  final Random _random;
  late int _handsUntilPulse;
  int _streak;
  BlackjackPulse? _pending;
  BlackjackPulseReward? _lastReward;
  var _askCountNext = true;

  int get streak => _streak;
  int get multiplier => _streak >= 3 ? 2 : 1;
  BlackjackPulse? get pending => _pending;
  BlackjackPulseReward? get lastReward => _lastReward;

  void _schedule() => _handsUntilPulse = 2 + _random.nextInt(3);

  BlackjackPulse? handCompleted(BlackjackShoe shoe) {
    if (!_isDue()) return null;
    return _pending = _question(shoe);
  }

  BlackjackPulse? runCount(BlackjackShoe shoe, {bool trueCountOnly = false}) =>
      _pending = _question(shoe, trueCountOnly: trueCountOnly);

  BlackjackPulse? bankrollHandCompleted(BlackjackSession game) {
    if (game.bankroll < highRollerUnit || !_isDue()) return null;
    if (_askCountNext && !game.willShuffle) {
      final count = _question(game.shoe, trueCountOnly: true);
      if (count != null) {
        _askCountNext = false;
        return _pending = count;
      }
    }
    _askCountNext = true;
    final count = _random.nextInt(7) - 1;
    return _pending = BlackjackPulse._(
      BlackjackPulseKind.betSize,
      highRollerRamp(count.toDouble()),
      highRollerBetUnits,
      game.shoe,
      scenarioCount: count,
    );
  }

  BlackjackPulse? firstPlayerDecision(BlackjackSession game,
      {bool immediate = false}) {
    final odds = blackjackNextCardOdds(game);
    if (odds == null || (!immediate && !_isDue())) return null;
    final (kind, favorable) =
        odds.bust > 0 && (odds.tenValue == 0 || _random.nextBool())
            ? (BlackjackPulseKind.bustChance, odds.bust)
            : (BlackjackPulseKind.tenChance, odds.tenValue);
    final answer = (100 * favorable / odds.total).round();
    final nearby = [
      for (final offset in [5, 10, 15])
        for (final direction in [-1, 1])
          if (answer + offset * direction >= 0 &&
              answer + offset * direction <= 100)
            answer + offset * direction,
    ]..shuffle(_random);
    final choices = [answer, ...nearby.take(3)]..shuffle(_random);
    return _pending = BlackjackPulse._(
      kind,
      answer,
      choices,
      game.shoe,
      playerTotal: blackjackValue(game.playerHands[game.activeHand]).total,
    );
  }

  bool _isDue() {
    if (_pending != null) throw StateError('Answer the pending pulse first.');
    if (--_handsUntilPulse > 0) return false;
    _schedule();
    return true;
  }

  BlackjackPulse? _question(BlackjackShoe shoe, {bool trueCountOnly = false}) {
    final seen = shoe.dealtCards;
    final left = shoe.remaining;
    final aces = shoe.deckCount * 4;
    final tens = shoe.deckCount * 16;
    final countLimit = min(shoe.deckCount * 20, min(seen, left));
    final kinds = trueCountOnly
        ? [BlackjackPulseKind.trueCount]
        : shoe.deckCount == 1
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
        BlackjackPulseKind.bustChance ||
        BlackjackPulseKind.tenChance ||
        BlackjackPulseKind.betSize =>
          throw StateError('Only count questions use these choices.'),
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

  BlackjackPulseReward answer(int choice, Duration elapsed,
      {bool preserveStreak = false}) {
    final pulse = _pending;
    if (pulse == null) throw StateError('No pending pulse.');
    if (!pulse.choices.contains(choice)) {
      throw ArgumentError.value(choice, 'choice');
    }
    if (elapsed.isNegative) throw ArgumentError.value(elapsed, 'elapsed');
    _pending = null;
    final correct = choice == pulse.answer;
    _streak = correct
        ? _streak + 1
        : preserveStreak
            ? _streak
            : 0;
    final speedBonus = correct && elapsed <= blackjackFastAnswer ? 100 : 0;
    return _lastReward = (
      correct: correct,
      streak: streak,
      multiplier: multiplier,
      speedBonus: speedBonus,
      chips: correct ? 100 * multiplier + speedBonus : 0,
    );
  }
}
