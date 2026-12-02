import 'dart:math';

import 'bot_table.dart';
import 'cards.dart';
import 'hand_evaluator.dart';
import 'hand_range.dart';
import 'holdem.dart';
import 'odds.dart';
import 'poker_decision_model.dart';

enum BeginnerGrade { good, okay, mistake }

enum BeginnerChart { open, call, threeBet }

enum BeginnerReason {
  openRange,
  facingOpen,
  facingReraise,
  freeCheck,
  modeledEv
}

enum BeginnerDraw { flush, straight }

typedef BeginnerStrength = ({HandCategory made, BeginnerDraw? draw});
typedef BeginnerDecision = ({
  BeginnerGrade grade,
  ActionType betterAction,
  int? betterTo,
  BeginnerReason reason,
  double? evGap,
});

abstract final class PokerBeginner {
  static const window = 100;
  static const target = 70;
  static const closeEvPotFraction = .05;

  static final _charts = {
    TablePosition.underTheGun: _ranges(
        '77+, A9s+, KTs+, QTs+, JTs, T9s, AJo+, KQo',
        '88+, AQs+, KQs, AQo+',
        'QQ+, AKs, AKo'),
    TablePosition.hijack: _ranges(
        '66+, A8s+, KTs+, QTs+, J9s+, T9s, 98s, ATo+, KJo+, QJo',
        '77+, AJs+, KQs, QJs, AQo+',
        'QQ+, AKs, AKo'),
    TablePosition.cutoff: _ranges(
        '44+, A2s+, K8s+, Q9s+, J9s+, T8s+, 98s, 87s, 76s, A9o+, KTo+, QTo+, JTo',
        '66+, ATs+, KJs+, QJs, JTs, T9s, AJo+, KQo',
        'JJ+, AQs+, A5s, AKo'),
    TablePosition.button: _ranges(
        '22+, A2s+, K6s+, Q8s+, J8s+, T8s+, 98s, 87s, 76s, A8o+, KTo+, QTo+, JTo',
        '55+, A9s+, KTs+, QTs+, JTs, T9s, 98s, ATo+, KJo+, QJo',
        'TT+, AJs+, KQs, A5s, AQo+'),
    TablePosition.smallBlind: _ranges(
        '22+, A2s+, K8s+, Q9s+, J9s+, T8s+, 98s, 87s, 76s, A8o+, KTo+, QTo+, JTo',
        '88+, AJs+, KQs, AQo+',
        'TT+, AJs+, KQs, A5s, A4s, AQo+'),
    TablePosition.bigBlind: _ranges(
        '22+, A2s+, K8s+, Q9s+, J9s+, T8s+, 98s, 87s, A8o+, KTo+, QTo+, JTo',
        '22+, A2s+, K7s+, Q9s+, J9s+, T8s+, 98s, 87s, 76s, A9o+, KTo+, QTo+, JTo',
        'TT+, AJs+, KQs, A5s, AQo+'),
  };
  static final _reraise = HandRange.parse('QQ+, AKs, AKo');
  static final _premium = HandRange.parse('KK+');

  static Map<BeginnerChart, HandRange> _ranges(
          String open, String call, String threeBet) =>
      {
        BeginnerChart.open: HandRange.parse(open),
        BeginnerChart.call: HandRange.parse(call),
        BeginnerChart.threeBet: HandRange.parse(threeBet),
      };

  static HandRange chart(TablePosition position, BeginnerChart mode) {
    final ranges = _charts[position]!;
    final range = ranges[mode]!;
    if (mode != BeginnerChart.call) return range;
    return HandRange.fromCells(
        range.cells.difference(ranges[BeginnerChart.threeBet]!.cells));
  }

  static bool _aggressive(ActionType? type) =>
      type == ActionType.bet || type == ActionType.raise;

  static ActionType preflopAction({
    required TablePosition position,
    required List<Card> hole,
    required int raises,
    required bool canCheck,
    required bool canRaise,
  }) {
    final [a, b] = hole;
    if (raises == 0) {
      if (canRaise && chart(position, BeginnerChart.open).contains(a, b)) {
        return ActionType.raise;
      }
      return canCheck ? ActionType.check : ActionType.fold;
    }
    if (canCheck) return ActionType.check;
    final raise =
        raises == 1 ? chart(position, BeginnerChart.threeBet) : _premium;
    if (raise.contains(a, b)) {
      return canRaise ? ActionType.raise : ActionType.call;
    }
    final call = raises == 1 ? chart(position, BeginnerChart.call) : _reraise;
    return call.contains(a, b) ? ActionType.call : ActionType.fold;
  }

  static BeginnerDecision grade(
      BotTableView view, PlayerAction action, HeroAnalysis analysis) {
    if (!view.heroTurn) throw StateError('Not the hero’s decision.');
    final hero = view.seats[BotTableSession.hero];
    final hand = hero.hand!;
    final legal = view.legal!;
    if (view.street == BettingStreet.preflop) {
      final raises =
          view.actions.where((p) => _aggressive(p.action.type)).length;
      final best = preflopAction(
        position: hero.position!,
        hole: hand.holeCards,
        raises: raises,
        canCheck: legal.canCheck,
        canRaise: legal.aggression != null,
      );
      final quality = action.type == best
          ? BeginnerGrade.good
          : best == ActionType.raise &&
                  (legal.canCheck
                      ? action.type == ActionType.check
                      : raises > 0 && action.type == ActionType.call)
              ? BeginnerGrade.okay
              : BeginnerGrade.mistake;
      return (
        grade: quality,
        betterAction: best,
        betterTo: null,
        reason: raises == 0
            ? BeginnerReason.openRange
            : raises == 1
                ? BeginnerReason.facingOpen
                : BeginnerReason.facingReraise,
        evGap: null,
      );
    }

    final live = [
      for (var seat = 1; seat < view.seats.length; seat++)
        if (view.seats[seat].hand?.folded == false) seat,
    ];
    final aggression = view.actions
        .where((p) => live.contains(p.seat) && _aggressive(p.action.type))
        .lastOrNull;
    final opponent = aggression?.seat ?? live.first;
    final other = view.seats[opponent].hand!;
    final plays = view.actions.where((play) => play.seat == opponent);
    final preflop = plays.where((p) => p.street == BettingStreet.preflop);
    final preflopPlay =
        preflop.where((p) => _aggressive(p.action.type)).lastOrNull ??
            preflop.lastOrNull;
    final postflopPlay = plays
        .where((p) =>
            p.street != BettingStreet.preflop &&
            p.action.type != ActionType.check)
        .lastOrNull;
    final targets = {
      if (legal.aggression != null) ...[
        for (final fraction in [.33, .75, 1.0])
          view.targetForPotFraction(fraction),
        legal.maxTo!,
      ],
      if (_aggressive(action.type)) action.amount!,
    }.toList();
    final calledTo = hand.streetContribution + legal.toCall;
    final otherCap = live
        .map((seat) => view.seats[seat].hand!)
        .map((seat) => seat.stack + seat.streetContribution)
        .reduce(max);
    final raises = [
      for (final target in targets)
        (
          cost: max(
              legal.toCall, min(target, otherCap) - hand.streetContribution),
          opponentCost:
              max(0, min(target - other.streetContribution, other.stack)),
        ),
    ];
    final model = PokerDecisionModel.estimate(
      hero: hand.holeCards,
      board: view.board,
      style: BotTableSession.styleAt(opponent),
      preflop: preflopPlay?.action.type,
      postflop: postflopPlay?.action.type,
      pot: view.pot,
      seed: view.number * 7919 + view.actions.length,
      raises: raises,
      potSized: [
        for (final target in targets)
          target - calledTo >= (view.pot + legal.toCall) * .75
      ],
    );
    final headsUp = live.length == 1;
    final headsUpEquity = model?.equity ?? analysis.equity;
    final equity =
        headsUp ? headsUpEquity : min(analysis.equity, headsUpEquity);
    final passive = legal.canCheck ? ActionType.check : ActionType.call;
    final passiveEv = PokerDecisionModel.callEv(view.pot, legal.toCall, equity);
    final options = [
      (passive, null, passiveEv),
      (ActionType.fold, null, 0.0),
      for (var i = 0; i < targets.length; i++)
        (
          legal.aggression!,
          targets[i],
          headsUp && other.stack > 0 && model != null
              ? model.raiseEvs[i]
              : PokerDecisionModel.callEv(
                  view.pot + raises[i].opponentCost, raises[i].cost, equity),
        ),
    ];
    final best = options.reduce((a, b) => b.$3 > a.$3 ? b : a);
    final chosen = options.firstWhere(
        (pick) => pick.$1 == action.type && pick.$2 == action.amount);
    final gap = best.$3 - chosen.$3;
    return (
      grade: action.type == ActionType.fold && legal.canCheck
          ? BeginnerGrade.mistake
          : gap < .01
              ? BeginnerGrade.good
              : gap <= view.pot * closeEvPotFraction
                  ? BeginnerGrade.okay
                  : BeginnerGrade.mistake,
      betterAction: action.type == ActionType.fold && legal.canCheck
          ? ActionType.check
          : best.$1,
      betterTo:
          action.type == ActionType.fold && legal.canCheck ? null : best.$2,
      reason: action.type == ActionType.fold && legal.canCheck
          ? BeginnerReason.freeCheck
          : BeginnerReason.modeledEv,
      evGap: action.type == ActionType.fold && legal.canCheck ? passiveEv : gap,
    );
  }

  static BeginnerStrength strength(List<Card> hole, List<Card> board) {
    if (board.isEmpty) {
      return (
        made: hole[0].rank == hole[1].rank
            ? HandCategory.pair
            : HandCategory.highCard,
        draw: null
      );
    }
    final all = [...hole, ...board];
    final made = HandEvaluator.evaluate(all).category;
    if (board.length < 5 && made.index < HandCategory.straight.index) {
      if (hole
          .any((card) => all.where((c) => c.suit == card.suit).length == 4)) {
        return (made: made, draw: BeginnerDraw.flush);
      }
      final outs = OutsCalculator.calculate(
          hero: hole, board: board, targetCategory: HandCategory.straight);
      if (outs.outs.isNotEmpty)
        return (made: made, draw: BeginnerDraw.straight);
    }
    return (made: made, draw: null);
  }

  static int accuracy(Iterable<BeginnerGrade> grades) {
    if (grades.isEmpty) return 0;
    return (100 *
            grades.where((grade) => grade != BeginnerGrade.mistake).length /
            grades.length)
        .round();
  }
}
