import 'dart:math';

import 'bot_table.dart';
import 'hand_evaluator.dart';
import 'holdem.dart';
import 'odds.dart';
import 'poker_decision_model.dart';

enum PokerPulseKind {
  potOdds,
  winChance,
  drawOdds,
  decision,
  bestAction,
  betSizing,
  callEv,
}

const pokerFastAnswer = Duration(seconds: 6);
const pokerFastBonus = 10;

final class PokerPulse {
  PokerPulse._(this.kind, this.answer, List<int> choices,
      {this.draw,
      this.outs,
      this.cardsToCome,
      this.equityPercent,
      this.potOddsPercent,
      this.drawProbability,
      this.evChips,
      this.opponent,
      this.preflopPlay,
      this.postflopPlay,
      this.followUp})
      : choices = List.unmodifiable(choices);

  final PokerPulseKind kind;
  final int answer;
  final List<int> choices;
  final HandCategory? draw;
  final int? outs;
  final int? cardsToCome;
  final int? equityPercent;
  final int? potOddsPercent;
  final double? drawProbability;
  final int? evChips;
  final int? opponent;
  final TableAction? preflopPlay;
  final TableAction? postflopPlay;
  final PokerPulse? followUp;

  static PokerPulse? generate(PokerPulseKind kind, BotTableView view,
      {required int seed}) {
    if (!view.heroTurn) return null;
    final board = view.board;
    if (board.length != 3 && board.length != 4) return null;
    final heroSeat = view.seats[BotTableSession.hero].hand!;
    final hero = heroSeat.holeCards;
    final pot = view.pot;
    final legal = view.legal!;
    final toCall = legal.toCall;
    final random = Random(seed);
    final requiredEquity = PokerOdds.potOdds(pot, toCall);
    final potOdds = (requiredEquity * 100).round();
    final live = [
      for (var i = 1; i < view.seats.length; i++)
        if (view.seats[i].hand?.folded == false) i,
    ];
    final opponent = live.length == 1 ? live.single : null;
    final plays = view.actions.where((play) => play.seat == opponent).toList();
    final preflop = plays.where((p) => p.street == BettingStreet.preflop);
    final preflopPlay =
        preflop.where((p) => _aggression(p.action.type)).lastOrNull ??
            preflop.lastOrNull;
    final postflopPlay = plays
        .where((p) =>
            p.street != BettingStreet.preflop &&
            p.action.type != ActionType.check)
        .lastOrNull;
    PokerRangeEstimate? estimate([List<PokerRaise> raises = const []]) =>
        opponent == null || (preflopPlay == null && postflopPlay == null)
            ? null
            : PokerDecisionModel.estimate(
                hero: hero,
                board: board,
                style: BotTableSession.styleAt(opponent),
                preflop: preflopPlay?.action.type,
                postflop: postflopPlay?.action.type,
                pot: pot,
                seed: seed,
                raises: raises,
              );

    PokerPulse? continuation() {
      if (toCall == 0) return null;
      final model = estimate();
      if (model == null) return null;
      final equity = (model.equity * 100).round();
      if (equity == potOdds) return null;
      return PokerPulse._(
        PokerPulseKind.decision,
        equity > potOdds ? 0 : 3,
        [0, 1, 2, 3]..shuffle(random),
        equityPercent: equity,
        potOddsPercent: potOdds,
        evChips: PokerDecisionModel.callEv(pot, toCall, model.equity).round(),
        opponent: opponent,
        preflopPlay: preflopPlay,
        postflopPlay: postflopPlay,
      );
    }

    switch (kind) {
      case PokerPulseKind.potOdds:
        final followUp = continuation();
        if (followUp == null) return null;
        return PokerPulse._(kind, potOdds, _choices(potOdds, 0, 50, 5, random),
            followUp: followUp);
      case PokerPulseKind.decision:
        return continuation();
      case PokerPulseKind.winChance:
        if (preflopPlay == null && postflopPlay == null) return null;
        final model = estimate();
        if (model == null) return null;
        final win = (model.wins * 100).round();
        return PokerPulse._(kind, win, _choices(win, 0, 100, 5, random),
            opponent: opponent,
            preflopPlay: preflopPlay,
            postflopPlay: postflopPlay);
      case PokerPulseKind.drawOdds:
        for (final (category, outCount) in [
          (HandCategory.flush, 9),
          (HandCategory.straight, 8)
        ]) {
          final outs = OutsCalculator.calculate(
              hero: hero, board: board, targetCategory: category);
          if (outs.outs.length != outCount) continue;
          final cardsToCome = 5 - board.length;
          final probability =
              PokerDecisionModel.drawChance(outCount, outs.unseen, cardsToCome);
          final exact = (probability * 100).round();
          return PokerPulse._(kind, exact, _choices(exact, 0, 100, 5, random),
              draw: category,
              outs: outCount,
              cardsToCome: cardsToCome,
              drawProbability: probability);
        }
        return null;
      case PokerPulseKind.bestAction:
        if (toCall == 0 ||
            opponent == null ||
            legal.aggression != ActionType.raise) {
          return null;
        }
        final other = view.seats[opponent].hand!;
        final cap = min(legal.maxTo!, other.stack + other.streetContribution);
        final calledTo = heroSeat.streetContribution + toCall;
        final half = calledTo + ((pot + toCall) * .5).round();
        final full = calledTo + pot + toCall;
        if (half < legal.minTo! || full > cap) return null;
        final model = estimate([
          for (final target in [half, full])
            (
              cost: target - heroSeat.streetContribution,
              opponentCost: target - other.streetContribution
            ),
        ]);
        if (model == null) return null;
        final evs = [
          0.0,
          PokerDecisionModel.callEv(pot, toCall, model.equity),
          ...model.raiseEvs
        ];
        final order = [0, 1, 2, 3]..sort((a, b) => evs[b].compareTo(evs[a]));
        final best = order.first;
        if (evs[best] - evs[order[1]] < max(5, pot * .025)) return null;
        if (best >= 2 && model.calledRaiseEvs[best - 2] <= max(0, evs[1])) {
          return null;
        }
        return PokerPulse._(kind, best, [0, 1, 2, 3]..shuffle(random),
            evChips: evs[best].round(),
            opponent: opponent,
            preflopPlay: preflopPlay,
            postflopPlay: postflopPlay);
      case PokerPulseKind.betSizing:
        if (board.length != 4 ||
            opponent == null ||
            legal.aggression != ActionType.bet) {
          return null;
        }
        final equity = [13, 19, 24, 28][random.nextInt(4)];
        final drawChance = equity / 100;
        final bets = [
          for (final factor in [.25, 1 / 3, .5, .75]) (pot * factor).round()
        ];
        if (bets.first < legal.minTo! ||
            bets.last > min(legal.maxTo!, view.seats[opponent].stack)) {
          return null;
        }
        final best = bets.firstWhere(
            (bet) => PokerDecisionModel.priceAfterBet(pot, bet) > drawChance);
        return PokerPulse._(kind, best, bets..shuffle(random),
            equityPercent: equity);
      case PokerPulseKind.callEv:
        if (toCall == 0) return null;
        final equity =
            (potOdds + [-12, -8, 8, 12][random.nextInt(4)]).clamp(5, 95);
        final ev = PokerDecisionModel.callEv(pot, toCall, equity / 100).round();
        final step = max(5, (toCall * .16).round());
        return PokerPulse._(
            kind, ev, _choices(ev, ev - step * 3, ev + step * 3, step, random),
            equityPercent: equity);
    }
  }
}

bool _aggression(ActionType type) =>
    type == ActionType.bet || type == ActionType.raise;

List<int> _choices(int answer, int min, int max, int step, Random random) {
  final nearby = [
    for (var offset = step; offset <= step * 3; offset += step)
      for (final value in [answer - offset, answer + offset])
        if (value >= min && value <= max) value,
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
  PokerPulse? get pending => _pending;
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
      _remaining.addAll(PokerPulseKind.values
          .where((kind) => kind != PokerPulseKind.decision));
      _remaining.shuffle(_random);
    }
    final candidates = [
      ..._remaining,
      if (view.street == BettingStreet.turn)
        ...PokerPulseKind.values.where((kind) =>
            kind != PokerPulseKind.decision && !_remaining.contains(kind)),
    ];
    for (final kind in candidates) {
      final pulse =
          PokerPulse.generate(kind, view, seed: _random.nextInt(1 << 31));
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
    _pending = pulse.followUp;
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
