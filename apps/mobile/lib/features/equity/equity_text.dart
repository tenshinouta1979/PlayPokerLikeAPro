import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';

String equityStageLabel(AppLocalizations text, EquityStage stage) =>
    switch (stage) {
      EquityStage.outs => text.equityOutsStage,
      EquityStage.ruleOfTwoAndFour => text.equityRuleStage,
      EquityStage.comboDraws => text.equityComboStage,
      EquityStage.dirtyOuts => text.equityDirtyStage,
    };

String gradeLabel(AppLocalizations text, PuzzleGrade grade) => switch (grade) {
  PuzzleGrade.s => text.gradeS,
  PuzzleGrade.a => text.gradeA,
  PuzzleGrade.b => text.gradeB,
  PuzzleGrade.c => text.gradeC,
};

String equityQuestionLabel(AppLocalizations text, EquityPuzzle puzzle) {
  final draw = switch (puzzle.draw) {
    DrawKind.straight => text.drawStraight,
    DrawKind.flush => text.drawFlush,
    DrawKind.straightOrFlush => text.drawCombo,
  };
  return switch (puzzle.question) {
    EquityQuestion.outsCount =>
      puzzle.cleanOnly
          ? text.equityCountClean(draw)
          : text.equityCountOuts(draw),
    EquityQuestion.hitNext =>
      puzzle.cleanOnly ? text.equityCleanNext(draw) : text.equityHitNext(draw),
    EquityQuestion.hitByRiver =>
      puzzle.cleanOnly
          ? text.equityCleanRiver(draw)
          : text.equityHitRiver(draw),
    EquityQuestion.equityVsKnown => text.equityShowdownQuestion,
  };
}

String equityStreetLabel(AppLocalizations text, EquityPuzzle puzzle) =>
    puzzle.board.length == 4
    ? text.equityTurnRiver
    : puzzle.explanation.draws == 1
    ? text.equityFlopTurn
    : text.equityFlopRiver;

String percentLabel(AppLocalizations text, double value, {int decimals = 1}) =>
    NumberFormat.decimalPercentPattern(
      locale: text.localeName,
      decimalDigits: decimals,
    ).format(value / 100);

String equityFormula(AppLocalizations text, EquityPuzzle puzzle) {
  final details = puzzle.explanation;
  final exact = percentLabel(text, puzzle.exactAnswer, decimals: 2);
  switch (puzzle.question) {
    case EquityQuestion.outsCount:
      return puzzle.cleanOnly
          ? text.equityCleanFormula(
              details.outs.length,
              details.dirtyCount,
              details.outCount,
            )
          : text.equityOutsFormula(details.outCount);
    case EquityQuestion.hitNext:
    case EquityQuestion.hitByRiver:
      final misses = details.unseen - details.outCount;
      if (details.draws == 1) {
        return text.equityNextFormula(details.outCount, details.unseen, exact);
      }
      return text.equityRiverFormula(
        misses,
        details.unseen,
        misses - 1,
        details.unseen - 1,
        exact,
      );
    case EquityQuestion.equityVsKnown:
      final showdown = details.showdown!;
      return text.equityShowdownFormula(
        showdown.wins,
        showdown.ties,
        showdown.trials,
        exact,
      );
  }
}
