import 'dart:math';

import 'cards.dart';
import 'hand_range.dart';
import 'holdem.dart';
import 'odds.dart';

enum BotStyle { nit, tag, lag, station, maniac }

final class BotProfile {
  const BotProfile._(
      this.vpip, this.pfr, this.aggressionFactor, this.bluffFrequency);

  factory BotProfile({
    required double vpip,
    required double pfr,
    required double aggressionFactor,
    required double bluffFrequency,
  }) {
    _probability(vpip, 'vpip');
    _probability(pfr, 'pfr');
    _probability(bluffFrequency, 'bluffFrequency');
    if (pfr > vpip || !aggressionFactor.isFinite || aggressionFactor < 0) {
      throw ArgumentError(
          'PFR must not exceed VPIP and aggression must be nonnegative.');
    }
    return BotProfile._(vpip, pfr, aggressionFactor, bluffFrequency);
  }

  static const nit = BotProfile._(.10, .07, 2, .05);
  static const tag = BotProfile._(.22, .17, 3, .12);
  static const lag = BotProfile._(.36, .28, 3.5, .24);
  static const station = BotProfile._(.55, .10, .5, .05);
  static const maniac = BotProfile._(.65, .45, 4, .35);

  static BotProfile preset(BotStyle style) => switch (style) {
        BotStyle.nit => nit,
        BotStyle.tag => tag,
        BotStyle.lag => lag,
        BotStyle.station => station,
        BotStyle.maniac => maniac,
      };

  final double vpip;
  final double pfr;
  final double aggressionFactor;
  final double bluffFrequency;

  /// Includes the threshold cell when it overlaps the desired VPIP.
  HandRange get openingRange => _range(vpip);
  HandRange get raisingRange => _range(pfr);

  static HandRange _range(double fraction) => HandRange.fromCells([
        for (final entry in _startingHands.entries)
          if (entry.value / 1326 < fraction) entry.key,
      ]);
}

final class BotDecisionEngine {
  BotDecisionEngine({int? seed}) : _random = Random(seed);
  final Random _random;

  PlayerAction decide(
    HandView hand,
    BotProfile profile, {
    int equityIterations = 750,
  }) {
    final actor = hand.actor;
    final legal = hand.actions;
    if (actor == null ||
        legal == null ||
        hand.seats[actor].holeCards.length != 2) {
      throw ArgumentError('A view for the active seat is required.');
    }
    final seat = hand.seats[actor];
    PlayerAction passive() =>
        legal.canCheck ? const PlayerAction.check() : const PlayerAction.call();
    PlayerAction giveUp() =>
        legal.canCheck ? const PlayerAction.check() : const PlayerAction.fold();
    PlayerAction aggressive(double potFraction) {
      final paid = seat.streetContribution + legal.toCall;
      final size = paid + ((hand.pot + legal.toCall) * potFraction).round();
      final target = size.clamp(legal.minTo!, legal.maxTo!);
      return legal.aggression == ActionType.bet
          ? PlayerAction.bet(target)
          : PlayerAction.raiseTo(target);
    }

    final opponents = hand.seats.where((seat) => !seat.folded).length - 1;
    final odds = PokerOdds.potOdds(hand.pot, legal.toCall);
    final stationTolerance = .08 * max(0, 1 - profile.aggressionFactor);
    double estimateEquity() => EquityCalculator.monteCarlo(
          hero: seat.holeCards,
          board: hand.board,
          unknownOpponents: opponents,
          iterations: equityIterations,
          seed: _random.nextInt(1 << 31),
        ).equity;

    if (hand.street == BettingStreet.preflop) {
      final cell = HandRange.cellFor(seat.holeCards[0], seat.holeCards[1]);
      final percentile = (_startingHands[cell]! +
              _random.nextDouble() * HandRange.combinationsForCell(cell)) /
          1326;
      if (percentile >= profile.vpip) return giveUp();
      if (!legal.canCheck && estimateEquity() + stationTolerance < odds) {
        return giveUp();
      }
      if (legal.aggression != null && percentile < profile.pfr) {
        return aggressive(.75);
      }
      return passive();
    }
    final equity = estimateEquity();
    final strength = 1 / (opponents + 1);
    final canAggress = legal.aggression != null;
    if (canAggress &&
        equity >= max(strength, odds) &&
        _random.nextDouble() <
            profile.aggressionFactor / (1 + profile.aggressionFactor)) {
      return aggressive(equity >= .75 ? .75 : .5);
    }
    if (canAggress &&
        equity < strength &&
        hand.board.any((c) => c.rank == Rank.ace) &&
        _random.nextDouble() < profile.bluffFrequency) {
      return aggressive(.5);
    }
    return equity + stationTolerance >= odds ? passive() : giveUp();
  }
}

enum CoachCode {
  ok,
  missedValue,
  negativeEvCall,
  foldWhenCheckAvailable,
  foldAbovePotOdds,
}

final class CoachFeedback {
  const CoachFeedback._(this.code, this.modeledEv, this.requiredEquity);
  final CoachCode code;
  final double modeledEv;
  final double requiredEquity;
}

abstract final class EvCoach {
  /// [risk] is additional chips committed by the action; [pot] is the pot
  /// before committing those chips. On a fold, [toCall] is what calling would
  /// have cost. This is a simplified showdown model.
  static CoachFeedback evaluate({
    required ActionType action,
    required double equity,
    required int pot,
    required int risk,
    int toCall = 0,
  }) {
    _probability(equity, 'equity');
    RangeError.checkNotNegative(pot, 'pot');
    RangeError.checkNotNegative(risk, 'risk');
    RangeError.checkNotNegative(toCall, 'toCall');
    if (action == ActionType.fold) {
      final odds = PokerOdds.potOdds(pot, toCall);
      final code = toCall == 0
          ? CoachCode.foldWhenCheckAvailable
          : equity >= odds + .05
              ? CoachCode.foldAbovePotOdds
              : CoachCode.ok;
      return CoachFeedback._(code, 0, odds);
    }
    final odds = action == ActionType.call ? PokerOdds.potOdds(pot, risk) : 0.0;
    final ev = equity * pot - (1 - equity) * risk;
    final smallBet = (action == ActionType.bet || action == ActionType.raise) &&
        risk * 10 < pot;
    final code = action == ActionType.call && equity < odds
        ? CoachCode.negativeEvCall
        : equity >= .75 && (action == ActionType.check || smallBet)
            ? CoachCode.missedValue
            : CoachCode.ok;
    return CoachFeedback._(code, ev, odds);
  }
}

void _probability(double value, String name) {
  if (!value.isFinite || value < 0 || value > 1) {
    throw ArgumentError.value(value, name, 'Expected a probability in [0, 1].');
  }
}

final Map<int, int> _startingHands = (() {
  double strength(int cell) {
    final a = 14 - cell ~/ 13;
    final b = 14 - cell % 13;
    final high = max(a, b);
    final low = min(a, b);
    if (a == b) return max(5, high * 1.4);
    final gap = high - low;
    return high * .7 +
        low * .2 +
        (a > b ? 2 : 0) -
        ([0, 0, 1, 2, 4][min(4, gap)]) +
        (high < 12 && gap < 3 ? .75 : 0);
  }

  final ordered = List.generate(169, (index) => index)
    ..sort((a, b) {
      final order = strength(b).compareTo(strength(a));
      return order != 0 ? order : a.compareTo(b);
    });
  final result = <int, int>{};
  var offset = 0;
  for (final cell in ordered) {
    result[cell] = offset;
    offset += HandRange.combinationsForCell(cell);
  }
  return result;
})();
