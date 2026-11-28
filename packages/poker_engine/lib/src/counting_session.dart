import 'dart:math';

import 'cards.dart';
import 'energy.dart';
import 'training.dart';

enum CountingPhase { draw, discard, quiz, review, complete }

enum CardSightSource { startingHand, playerDraw, opponentDiscard }

enum QuizOutcome { correct, incorrect, timedOut }

final class CardSight {
  const CardSight(this.card, this.turn, this.source);
  final Card card;
  final int turn;
  final CardSightSource source;
}

final class CountingReview {
  CountingReview._(this.outcome, List<CardSight> sightings)
      : sightings = List.unmodifiable(sightings);

  final QuizOutcome outcome;
  final List<CardSight> sightings;
}

final class CountingResult {
  const CountingResult._(this.score, this.stars);
  final int score;
  final int stars;
  bool get passed => stars >= 2;
}

final class CountingSession {
  CountingSession(this.stage, {int? seed, Clock? clock})
      : _clock = clock ?? DateTime.now,
        _deck = DeckManager.forStage(stage, seed: seed),
        _generator = QuizGenerator(stage, seed: seed),
        _random = Random(seed) {
    for (var i = 0; i < 2; i++) {
      _dealPlayer(CardSightSource.startingHand);
      _opponent.add(_deck.deal());
    }
    _resumeWithOpponent = false;
    if (!_interrupt()) _turn = 1;
  }

  final CountingStage stage;
  final Clock _clock;
  final DeckManager _deck;
  final QuizGenerator _generator;
  final Random _random;
  final List<Card> _player = [];
  final List<Card> _opponent = [];
  final List<CardSight> _seen = [];
  int _turn = 0;
  int _score = 0;
  int _stars = 1;
  CountingPhase _phase = CountingPhase.draw;
  Card? _discardTop;
  CountingQuiz? _quiz;
  DateTime? _deadline;
  CountingReview? _review;
  CountingResult? _result;
  bool _resumeWithOpponent = false;
  bool _pauseAfterDiscard = false;

  CountingPhase get phase => _phase;
  int get turn => _turn;
  int get score => _score;
  int get deckSize => stage.cards.length;
  int get remaining => _deck.remaining;
  int get opponentHandSize => _opponent.length;
  List<Card> get playerHand => List.unmodifiable(_player);
  Card? get discardTop => _discardTop;
  CountingQuiz? get quiz => _quiz;
  CountingReview? get review => _review;
  CountingResult? get result => _result;
  DateTime? get quizDeadline => _deadline;
  Duration get quizDuration => switch (stage) {
        CountingStage.mini => const Duration(seconds: 15),
        CountingStage.half => const Duration(seconds: 12),
        CountingStage.full => const Duration(seconds: 9),
      };
  Duration get quizTimeRemaining {
    final remaining = _deadline?.difference(_clock()) ?? Duration.zero;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  void draw() {
    _expect(CountingPhase.draw);
    _dealPlayer(CardSightSource.playerDraw);
    _pauseAfterDiscard = _generator.shouldTrigger(deckSize - remaining);
    _phase = CountingPhase.discard;
  }

  void discard(Card card) {
    _expect(CountingPhase.discard);
    if (!_player.remove(card)) throw ArgumentError('Card is not in the hand.');
    _discardTop = card;
    _score += 10;
    _resumeWithOpponent = true;
    if (_pauseAfterDiscard) {
      _openQuiz();
    } else {
      _opponentTurn();
    }
  }

  void answer(int index) {
    _expect(CountingPhase.quiz);
    RangeError.checkValidIndex(index, List.filled(_quiz!.choiceCount, null));
    final remaining = quizTimeRemaining;
    if (remaining == Duration.zero) {
      _resolve(QuizOutcome.timedOut);
    } else if (index == _quiz!.answerIndex) {
      _score += 100;
      _stars = quizDuration - remaining <= const Duration(seconds: 6) ? 3 : 2;
      _resolve(QuizOutcome.correct);
    } else {
      _resolve(QuizOutcome.incorrect);
    }
  }

  bool expireQuiz() {
    if (_phase != CountingPhase.quiz || quizTimeRemaining > Duration.zero) {
      return false;
    }
    _resolve(QuizOutcome.timedOut);
    return true;
  }

  void continueAfterReview() {
    _expect(CountingPhase.review);
    _quiz = null;
    _review = null;
    if (_resumeWithOpponent) {
      _opponentTurn();
    } else {
      _nextPlayerTurn();
    }
  }

  void _dealPlayer(CardSightSource source) {
    final card = _deck.deal();
    _player.add(card);
    _seen.add(CardSight(card, _turn, source));
  }

  void _opponentTurn() {
    if (remaining == 0) {
      _nextPlayerTurn();
      return;
    }
    _turn++;
    _opponent.add(_deck.deal());
    final discarded = _opponent.removeAt(_random.nextInt(_opponent.length));
    _discardTop = discarded;
    _seen.add(CardSight(discarded, _turn, CardSightSource.opponentDiscard));
    _resumeWithOpponent = false;
    if (!_interrupt()) _nextPlayerTurn();
  }

  void _nextPlayerTurn() {
    if (remaining == 0) {
      _phase = CountingPhase.complete;
      _result = CountingResult._(_score, _stars);
    } else {
      _turn++;
      _phase = CountingPhase.draw;
    }
  }

  bool _interrupt() {
    if (!_generator.shouldTrigger(deckSize - remaining)) return false;
    _openQuiz();
    return true;
  }

  void _openQuiz() {
    final visible = _seen.map((sight) => sight.card);
    _quiz = (_random.nextBool()
            ? _generator.mostLikelyOrNull(visible, minChoices: 4)
            : null) ??
        _generator.countRemaining(visible);
    _deadline = _clock().add(quizDuration);
    _phase = CountingPhase.quiz;
  }

  void _resolve(QuizOutcome outcome) {
    _review = CountingReview._(outcome, [
      if (outcome != QuizOutcome.correct)
        for (final sight in _seen)
          if (_quiz!.reviewTarget.matches(sight.card)) sight,
    ]);
    _deadline = null;
    _phase = CountingPhase.review;
  }

  void _expect(CountingPhase expected) {
    if (_phase != expected)
      throw StateError('Expected phase ${expected.name}.');
  }
}
