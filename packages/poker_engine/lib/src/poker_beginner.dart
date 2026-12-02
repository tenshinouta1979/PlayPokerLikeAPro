import 'dart:math';

import 'bot_table.dart';
import 'cards.dart';
import 'coaching_engine.dart';
import 'hand_evaluator.dart';
import 'holdem.dart';
import 'odds.dart';
import 'poker_decision_model.dart';

enum BeginnerGrade { good, okay, mistake }

enum BeginnerReason { preflop, freeCheck, modeledEv }

enum BeginnerDraw { flush, straight }

typedef BeginnerStrength = ({HandCategory made, BeginnerDraw? draw});
typedef BeginnerDecision = ({
  BeginnerGrade grade,
  ActionType betterAction,
  int? betterTo,
  BeginnerReason reason,
  double? evGap,
  PreflopCoaching? preflop,
});

abstract final class PokerBeginner {
  static const window = 100;
  static const target = 70;
  static const closeEvPotFraction = .05;

  static bool _aggressive(ActionType? type) =>
      type == ActionType.bet || type == ActionType.raise;

  static BeginnerDecision grade(
      BotTableView view, PlayerAction action, HeroAnalysis analysis) {
    if (!view.heroTurn) throw StateError('Not the hero’s decision.');
    final hero = view.seats[BotTableSession.hero];
    final hand = hero.hand!;
    final legal = view.legal!;
    if (view.street == BettingStreet.preflop) {
      final potState = view.actions.any((p) => _aggressive(p.action.type))
          ? PreflopPotState.facingOpen
          : PreflopPotState.unopened;
      final coaching = CoachingEngine.evaluate(
        hand.holeCards,
        potState,
        action.type,
        canCheck: legal.canCheck,
        canRaise: legal.aggression != null,
      );
      final best = switch (coaching.recommendedAction) {
        PreflopAction.fold => ActionType.fold,
        PreflopAction.call =>
          legal.canCheck ? ActionType.check : ActionType.call,
        PreflopAction.raise => legal.aggression!,
      };
      final passiveAlternative =
          coaching.recommendedAction == PreflopAction.raise &&
              (legal.canCheck
                  ? action.type == ActionType.check
                  : potState == PreflopPotState.facingOpen &&
                      action.type == ActionType.call);
      return (
        grade: coaching.isOptimal
            ? BeginnerGrade.good
            : passiveAlternative
                ? BeginnerGrade.okay
                : BeginnerGrade.mistake,
        betterAction: best,
        betterTo: null,
        reason: BeginnerReason.preflop,
        evGap: null,
        preflop: coaching,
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
      preflop: null,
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
