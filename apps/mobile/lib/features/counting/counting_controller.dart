import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:poker_engine/poker_engine.dart';

import 'counting_progress.dart';

typedef CountingSessionFactory = CountingSession Function(CountingStage, Clock);

enum CountingCue { draw, quiz, correct, incorrect }

typedef CountingEffect = void Function(CountingCue);

void countingHaptics(CountingCue cue) {
  if (kIsWeb) return;
  unawaited(switch (cue) {
    CountingCue.draw => HapticFeedback.lightImpact(),
    CountingCue.quiz => HapticFeedback.heavyImpact(),
    CountingCue.correct => HapticFeedback.mediumImpact(),
    CountingCue.incorrect => _wrongAnswerHaptic(),
  });
}

Future<void> _wrongAnswerHaptic() async {
  await HapticFeedback.mediumImpact();
  await Future<void>.delayed(const Duration(milliseconds: 90));
  await HapticFeedback.mediumImpact();
}

final class CountingController extends ChangeNotifier {
  CountingController({
    required this.session,
    required this.progress,
    required this.effect,
  }) {
    if (session.phase == CountingPhase.quiz) _startQuiz();
  }

  final CountingSession session;
  final CountingProgressController progress;
  final CountingEffect effect;
  Timer? _ticker;

  void draw() => _change(session.draw);
  void discard(Card card) => _change(() => session.discard(card));
  void answer(int index) => _change(() => session.answer(index));
  void continueRound() => _change(session.continueAfterReview);

  void _change(VoidCallback action) {
    final before = session.phase;
    final remaining = session.remaining;
    action();
    if (remaining != session.remaining) effect(CountingCue.draw);
    if (before != session.phase) {
      switch (session.phase) {
        case CountingPhase.quiz:
          _startQuiz();
        case CountingPhase.review:
          _ticker?.cancel();
          if (session.review!.outcome == QuizOutcome.correct) {
            effect(CountingCue.correct);
          } else {
            effect(CountingCue.incorrect);
            progress.spendHeart();
          }
        case CountingPhase.complete:
          progress.recordResult(session.stage, session.result!);
        case CountingPhase.draw:
        case CountingPhase.discard:
          break;
      }
    }
    notifyListeners();
  }

  void _startQuiz() {
    effect(CountingCue.quiz);
    _ticker = Timer.periodic(const Duration(milliseconds: 80), (_) {
      _change(session.expireQuiz);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
