import 'blackjack.dart';

const highRollerStartingBankroll = 100000;
const highRollerUnit = 1000;
const highRollerBetUnits = [1, 2, 4, 8];

int highRollerRamp(double trueCount) => switch (trueCount) {
      >= 4 => 8,
      >= 3 => 4,
      >= 2 => 2,
      _ => 1,
    };

double highRollerWagerCount(BlackjackSession game) =>
    game.willShuffle ? 0 : game.shoe.trueCount;

typedef HighRollerBetGrade = ({bool correct, bool badBet, int bonus});

HighRollerBetGrade gradeHighRollerBet({
  required int wager,
  required int bankroll,
  required double trueCount,
  int correctCountReward = 0,
}) {
  final ramp = highRollerRamp(trueCount);
  final cap = bankroll ~/ highRollerUnit;
  final target = highRollerBetUnits.lastWhere(
    (units) => units <= ramp && units <= cap,
    orElse: () => 0,
  );
  final correct = target != 0 && wager == target * highRollerUnit;
  return (
    correct: correct,
    badBet: trueCount <= 0 && wager > highRollerUnit,
    bonus: correct ? correctCountReward : 0,
  );
}
