import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('card IDs round-trip and have standard Hi-Lo weights', () {
    expect(Card.standardDeck.map((card) => card.id),
        List.generate(52, (id) => id));
    expect(Card.fromId(0), const Card(Suit.spades, Rank.two));
    expect(Card.fromId(51), const Card(Suit.clubs, Rank.ace));
    expect(Card.fromId(10).hiLoValue, -1);
    expect(Card.fromId(5).hiLoValue, 0);
    expect(Card.fromId(4).hiLoValue, 1);
    expect(() => Card.fromId(52), throwsRangeError);
  });

  test('seeded shoe tracks deals and burns, including duplicate deck copies',
      () {
    final a = DeckManager(deckCount: 4, seed: 29);
    final b = DeckManager(deckCount: 4, seed: 29);
    expect(a.activeCards, b.activeCards);
    expect(a.activeCards.where((card) => card.id == 0), hasLength(4));
    final dealt = a.deal();
    final burnt = a.burn();
    expect(a.burnedOrDealtCards, [dealt, burnt]);
    expect(a.runningCount, dealt.hiLoValue + burnt.hiLoValue);
    expect(a.trueCount, closeTo(a.runningCount / (206 / 52), 1e-12));
    while (a.remaining > 0) {
      a.deal();
    }
    expect(a.runningCount, 0);
    expect(a.trueCount, 0);
    expect(a.deal, throwsStateError);
    expect(() => DeckManager(deckCount: 5), throwsRangeError);
  });

  test('stage filters and one-shot seedable triggers', () {
    expect(
        CountingStage.values.map((stage) => stage.cards.length), [10, 26, 52]);
    expect(
        CountingStage.mini.cards.every((card) =>
            card.suit == Suit.spades &&
            (card.rank.value <= 10 || card.rank == Rank.ace)),
        isTrue);
    expect(CountingStage.half.cards.map((card) => card.suit).toSet(),
        {Suit.spades, Suit.hearts});
    for (final stage in CountingStage.values) {
      final size = stage.cards.length;
      final quiz = QuizGenerator(stage, seed: 4);
      expect(quiz.triggerAt, QuizGenerator(stage, seed: 4).triggerAt);
      expect(quiz.triggerAt,
          inInclusiveRange((size * .4).ceil(), (size * .75).floor()));
      expect(quiz.shouldTrigger(quiz.triggerAt - 1), isFalse);
      expect(quiz.shouldTrigger(quiz.triggerAt), isTrue);
      expect(quiz.shouldTrigger(quiz.triggerAt), isFalse);
    }
  });

  test('count quizzes use only visible cards and offer distinct bounded counts',
      () {
    for (final stage in CountingStage.values) {
      for (var seed = 0; seed < 10; seed++) {
        final generator = QuizGenerator(stage, seed: seed);
        final visible = DeckManager.forStage(stage, seed: seed)
            .activeCards
            .take(generator.triggerAt - 2)
            .toSet();
        final unseen = stage.cards.where((card) => !visible.contains(card));
        final quiz = generator.countRemaining(visible);
        expect(quiz.answer, unseen.where(quiz.target.matches).length);
        expect(quiz.choices, contains(quiz.answer));
        expect(quiz.choices.toSet(), hasLength(4));
        final possible = stage.cards.where(quiz.target.matches).length;
        expect(possible, inInclusiveRange(1, stage.cards.length - 1));
        for (final choice in quiz.choices) {
          expect(choice, inInclusiveRange(0, possible));
          expect(choice, lessThanOrEqualTo(unseen.length));
        }
      }
    }
  });

  test('mini-stage count questions use rank groups and prefer nearby choices',
      () {
    final stage = CountingStage.mini;
    final visible = stage.cards.where((card) =>
        [Rank.two, Rank.three, Rank.ten, Rank.ace].contains(card.rank));
    for (var seed = 0; seed < 40; seed++) {
      final quiz = QuizGenerator(stage, seed: seed).countRemaining(visible);
      expect(quiz.target.suit, isNull);
      expect(quiz.target.minimumRank, isNotNull);
      expect(quiz.target.matches(const Card(Suit.spades, Rank.two)), isFalse);
      expect(quiz.target.matches(const Card(Suit.spades, Rank.ace)), isTrue);
      expect(quiz.choices.every((choice) => (choice - quiz.answer).abs() <= 2),
          isTrue);
    }
  });

  test('when clamping removes choices, use only the nearest extra distractor',
      () {
    final stage = CountingStage.mini;
    final visible = stage.cards.take(5);
    final answers = <int>{};
    for (var seed = 0; seed < 40; seed++) {
      final quiz = QuizGenerator(stage, seed: seed).countRemaining(visible);
      answers.add(quiz.answer);
      expect(quiz.choices.toSet(), {
        quiz.answer - 3,
        quiz.answer - 2,
        quiz.answer - 1,
        quiz.answer,
      });
    }
    expect(answers, contains(5));
  });

  test('most-likely choices have one unambiguous winner and two-card odds', () {
    final stage = CountingStage.mini;
    final visible = stage.cards.take(5);
    final quiz = QuizGenerator(stage, seed: 15).mostLikely(visible);
    expect(quiz.choices, hasLength(4));
    expect(quiz.choices.every((target) => target.rank != null), isTrue);
    expect(
        quiz.choices.where((target) => stage.cards.skip(5).any(target.matches)),
        [quiz.answer]);
    expect(quiz.probability, closeTo(2 / 5, 1e-12));
  });
}
