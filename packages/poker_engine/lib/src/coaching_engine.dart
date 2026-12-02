import 'cards.dart';
import 'holdem.dart';
import 'preflop_hands.dart';

enum PreflopPotState { unopened, facingOpen }

enum PreflopAction { fold, call, raise }

enum PreflopReason {
  openStrong,
  openPlayable,
  raiseAgain,
  callStrong,
  callPair,
  foldAfterRaise,
  foldTrap,
  foldWeak,
  checkFree,
  callNoRaise,
}

enum NextStepTip {
  pair,
  bigPair,
  suitedAce,
  suitedConnector,
  highCards,
  weakHand
}

typedef PreflopFeedback = ({
  HandSummaryTag handSummary,
  PreflopReason actionReason,
  NextStepTip nextStepTip,
});

typedef PreflopCoaching = ({
  (Card, Card) holeCards,
  StartingHandTier tier,
  bool isOptimal,
  PreflopAction recommendedAction,
  PreflopFeedback feedback,
});

abstract final class CoachingEngine {
  static PreflopCoaching evaluate(
    List<Card> holeCards,
    PreflopPotState potState,
    ActionType userAction, {
    bool canCheck = false,
    bool canRaise = true,
  }) {
    final [first, second] = holeCards;
    final (tier, category, summary) = startingHandFor(first, second);
    final (ideal, reason) = switch ((tier, potState, category)) {
      (StartingHandTier.premium, PreflopPotState.facingOpen, _) => (
          PreflopAction.raise,
          PreflopReason.raiseAgain
        ),
      (
        StartingHandTier.premium || StartingHandTier.strong,
        PreflopPotState.unopened,
        _
      ) =>
        (PreflopAction.raise, PreflopReason.openStrong),
      (StartingHandTier.strong, _, _) => (
          PreflopAction.call,
          PreflopReason.callStrong
        ),
      (StartingHandTier.playable, PreflopPotState.unopened, _) => (
          PreflopAction.raise,
          PreflopReason.openPlayable
        ),
      (StartingHandTier.playable, _, StartingHandCategory.pocketPair) => (
          PreflopAction.call,
          PreflopReason.callPair
        ),
      (StartingHandTier.playable, _, _) => (
          PreflopAction.fold,
          PreflopReason.foldAfterRaise
        ),
      (StartingHandTier.trap, _, _) => (
          PreflopAction.fold,
          PreflopReason.foldTrap
        ),
      (StartingHandTier.trash, _, _) => (
          PreflopAction.fold,
          PreflopReason.foldWeak
        ),
    };
    final (recommended, actionReason) = switch (ideal) {
      PreflopAction.raise when !canRaise => canCheck
          ? (PreflopAction.call, PreflopReason.checkFree)
          : (PreflopAction.call, PreflopReason.callNoRaise),
      PreflopAction.fold || PreflopAction.call when canCheck => (
          PreflopAction.call,
          PreflopReason.checkFree
        ),
      _ => (ideal, reason),
    };
    final expected = switch (recommended) {
      PreflopAction.fold => ActionType.fold,
      PreflopAction.call => canCheck ? ActionType.check : ActionType.call,
      PreflopAction.raise => ActionType.raise,
    };
    final tip = switch ((tier, category)) {
      (
        StartingHandTier.premium || StartingHandTier.strong,
        StartingHandCategory.pocketPair
      ) =>
        NextStepTip.bigPair,
      (_, StartingHandCategory.pocketPair) => NextStepTip.pair,
      (StartingHandTier.trap || StartingHandTier.trash, _) =>
        NextStepTip.weakHand,
      (_, StartingHandCategory.suitedAce) => NextStepTip.suitedAce,
      (_, StartingHandCategory.suitedConnector) => NextStepTip.suitedConnector,
      _ => NextStepTip.highCards,
    };
    return (
      holeCards: (first, second),
      tier: tier,
      isOptimal: userAction == expected ||
          (expected == ActionType.raise && userAction == ActionType.bet),
      recommendedAction: recommended,
      feedback: (
        handSummary: summary,
        actionReason: actionReason,
        nextStepTip: tip
      ),
    );
  }
}
