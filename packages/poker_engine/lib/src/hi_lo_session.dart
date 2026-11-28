import 'cards.dart';
import 'energy.dart';

enum HiLoStage {
  oneDeck,
  twoDecks,
  threeDecks,
  fourDecks;

  int get deckCount => index + 1;
  int get cardsPerCheckpoint => 6 * deckCount;
}

enum HiLoPhase { dealing, question, review, complete }

enum HiLoQuestion { runningCount, trueCount }

enum HiLoOutcome { correct, incorrect, timedOut }

final class HiLoSession {
  HiLoSession(this.stage, {int? seed, Clock? clock})
      : _deck = DeckManager(deckCount: stage.deckCount, seed: seed),
        _clock = clock ?? DateTime.now;

  static const checkpointCount = 4;
  static const answerDuration = Duration(seconds: 15);
  final HiLoStage stage;
  final DeckManager _deck;
  final Clock _clock;
  HiLoPhase _phase = HiLoPhase.dealing;
  Card? _visibleCard;
  int _dealt = 0;
  int _checkpoint = 1;
  int _correct = 0;
  DateTime? _deadline;
  HiLoOutcome? _outcome;

  HiLoPhase get phase => _phase;
  Card? get visibleCard => _visibleCard;
  int get remaining => _deck.remaining;
  int get checkpoint => _checkpoint;
  int get correct => _correct;
  HiLoQuestion get question =>
      checkpoint.isOdd ? HiLoQuestion.runningCount : HiLoQuestion.trueCount;
  HiLoOutcome? get outcome => _outcome;
  int? get runningCount =>
      _phase == HiLoPhase.review ? _deck.runningCount : null;
  int get _answer => switch (question) {
        HiLoQuestion.runningCount => _deck.runningCount,
        HiLoQuestion.trueCount => _deck.trueCount.round(),
      };
  int? get answer => _phase == HiLoPhase.review ? _answer : null;
  Duration get timeRemaining {
    final remaining = _deadline?.difference(_clock()) ?? Duration.zero;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  int get stars => _phase != HiLoPhase.complete
      ? 0
      : switch (_correct) {
          4 => 3,
          3 => 2,
          _ => 1,
        };

  void deal() {
    if (_phase != HiLoPhase.dealing) throw StateError('Not dealing.');
    if (_dealt == stage.cardsPerCheckpoint) {
      _phase = HiLoPhase.question;
      _visibleCard = null;
      _deadline = _clock().add(answerDuration);
      return;
    }
    _visibleCard = _deck.deal();
    _dealt++;
  }

  bool expireQuestion() {
    if (_phase != HiLoPhase.question || timeRemaining > Duration.zero) {
      return false;
    }
    _resolve(HiLoOutcome.timedOut);
    return true;
  }

  void submit(int count) {
    if (_phase != HiLoPhase.question) throw StateError('No active question.');
    if (expireQuestion()) return;
    _resolve(count == _answer ? HiLoOutcome.correct : HiLoOutcome.incorrect);
  }

  void _resolve(HiLoOutcome outcome) {
    _outcome = outcome;
    _deadline = null;
    _phase = HiLoPhase.review;
    if (outcome == HiLoOutcome.correct) _correct++;
  }

  void continueAfterReview({bool outOfHearts = false}) {
    if (_phase != HiLoPhase.review) throw StateError('No active review.');
    if (_checkpoint == checkpointCount || outOfHearts) {
      _phase = HiLoPhase.complete;
    } else {
      _checkpoint++;
      _dealt = 0;
      _outcome = null;
      _phase = HiLoPhase.dealing;
    }
  }
}
