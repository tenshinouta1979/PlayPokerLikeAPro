import 'package:flutter/foundation.dart';
import 'package:poker_engine/poker_engine.dart';

import '../counting/counting_progress.dart';

typedef EquityPuzzleFactory = List<EquityPuzzle> Function(EquityStage);

enum EquityMode { practice, exam }

final class EquityController extends ChangeNotifier {
  EquityController({
    required List<EquityPuzzle> puzzles,
    required this.progress,
    required this.mode,
    required this.tick,
  }) : session = EquityTrainingSession(puzzles);

  final EquityTrainingSession session;
  final CountingProgressController progress;
  final EquityMode mode;
  final VoidCallback tick;
  double guess = 0;
  int index = 0;
  PuzzleAnswer? answer;
  bool finished = false;

  EquityPuzzle get puzzle => session.puzzles[index];
  bool get countsOuts => puzzle.question == EquityQuestion.outsCount;
  int get maximum => countsOuts ? puzzle.explanation.unseen : 100;

  void setGuess(double value) {
    final next = value.clamp(0, maximum).toDouble();
    if (answer != null || next == guess) return;
    if (guess.floor() != next.floor()) tick();
    guess = next;
    notifyListeners();
  }

  void lock() {
    if (answer != null || finished) return;
    answer = session.submit(guess);
    if (answer!.grade.losesHeart) progress.spendHeart();
    notifyListeners();
  }

  void advance() {
    if (answer == null || finished) return;
    if (session.complete) {
      progress.recordEquityResult(puzzle.stage, session.result!);
      finished = true;
    } else {
      index++;
      guess = 0;
      answer = null;
    }
    notifyListeners();
  }
}
