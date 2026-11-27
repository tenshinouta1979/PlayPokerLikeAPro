import 'package:flutter/material.dart' hide Card;
import 'package:flutter/material.dart' as material show Card;
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'counting_controller.dart';
import 'counting_progress.dart';
import 'counting_text.dart';

class CountingScreen extends StatefulWidget {
  const CountingScreen({
    super.key,
    required this.session,
    required this.progress,
    required this.effect,
  });

  final CountingSession session;
  final CountingProgressController progress;
  final CountingEffect effect;

  @override
  State<CountingScreen> createState() => _CountingScreenState();
}

class _CountingScreenState extends State<CountingScreen> {
  late final _controller = CountingController(
    session: widget.session,
    progress: widget.progress,
    effect: widget.effect,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pause() async {
    final text = AppLocalizations.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(text.pauseTitle),
        content: Text(text.pauseDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(text.leaveAction),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(text.resumeAction),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final session = widget.session;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final overlay =
            session.phase == CountingPhase.quiz ||
            session.phase == CountingPhase.review;
        final result = session.result;
        return Scaffold(
          appBar: AppBar(
            title: Text(stageLabel(text, session.stage)),
            automaticallyImplyLeading: result != null,
            leading: result == null
                ? IconButton(
                    onPressed: overlay ? null : _pause,
                    tooltip: text.pauseAction,
                    icon: const Icon(Icons.pause),
                  )
                : null,
          ),
          body: SafeArea(
            top: false,
            child: result != null
                ? _ResultPane(result: result)
                : Stack(
                    children: [
                      ExcludeFocus(
                        excluding: overlay,
                        child: ExcludeSemantics(
                          excluding: overlay,
                          child: _GameBoard(controller: _controller),
                        ),
                      ),
                      if (overlay) ...[
                        const Positioned.fill(
                          child: ModalBarrier(
                            color: Color(0xCC12151C),
                            dismissible: false,
                          ),
                        ),
                        Positioned.fill(
                          child: _QuizPane(controller: _controller),
                        ),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _GameBoard extends StatelessWidget {
  const _GameBoard({required this.controller});
  final CountingController controller;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = controller.session;
    final drawing = session.phase == CountingPhase.draw;
    final discarding = session.phase == CountingPhase.discard;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              material.Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 16,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          text.remainingDeck(
                            session.remaining,
                            session.deckSize,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          text.scoreValue(session.score),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _HandRow(
                            label: text.opponentHand,
                            cards: List.generate(
                              session.opponentHandSize,
                              (_) => const _CardFace(),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              children: [
                                Text(
                                  text.lastDiscard,
                                  style: theme.textTheme.labelLarge,
                                ),
                                const SizedBox(height: 6),
                                AnimatedSwitcher(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 200),
                                  child: session.discardTop == null
                                      ? SizedBox(
                                          height: 84,
                                          child: Center(
                                            child: Text(text.emptyDiscard),
                                          ),
                                        )
                                      : _CardFace(
                                          key: ValueKey(session.discardTop),
                                          card: session.discardTop,
                                        ),
                                ),
                              ],
                            ),
                          ),
                          _HandRow(
                            label: text.playerHand,
                            cards: [
                              for (final card in session.playerHand)
                                _CardFace(
                                  key: ValueKey(card),
                                  card: card,
                                  onTap: discarding
                                      ? () => controller.discard(card)
                                      : null,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      discarding ? text.chooseDiscard : text.drawHint,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: drawing ? controller.draw : null,
                      child: Text(text.drawAction),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HandRow extends StatelessWidget {
  const _HandRow({required this.label, required this.cards});
  final String label;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: cards,
      ),
    ],
  );
}

class _CardFace extends StatelessWidget {
  const _CardFace({super.key, this.card, this.onTap});
  final Card? card;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final label = card == null ? text.hiddenCard : cardLabel(text, card!);
    final visibleColor = switch (card?.suit) {
      Suit.hearts || Suit.diamonds => AppTheme.negative,
      _ => Colors.white,
    };
    final suit = switch (card?.suit) {
      Suit.spades => '♠',
      Suit.hearts => '♥',
      Suit.diamonds => '♦',
      Suit.clubs => '♣',
      null => '',
    };
    final border = BorderRadius.circular(10);
    return Semantics(
      label: onTap == null ? label : text.discardCard(label),
      button: onTap != null,
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: border,
          side: BorderSide(
            color: onTap != null
                ? AppTheme.gold
                : Theme.of(context).colorScheme.outline,
          ),
        ),
        child: InkWell(
          borderRadius: border,
          onTap: onTap,
          child: ExcludeSemantics(
            child: SizedBox(
              width: 62,
              height: 84,
              child: Center(
                child: card == null
                    ? const Icon(Icons.style_outlined, color: AppTheme.gold)
                    : Text(
                        '${card!.rank.value == 10 ? '10' : card!.rank.symbol}\n$suit',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: visibleColor,
                          fontWeight: FontWeight.bold,
                          height: 1.15,
                          fontSize: 21,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuizPane extends StatelessWidget {
  const _QuizPane({required this.controller});
  final CountingController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = AppLocalizations.of(context);
    final session = controller.session;
    final question = session.quiz!;
    final review = session.review;
    final milliseconds = session.quizTimeRemaining.inMilliseconds;
    final correct = review?.outcome == QuizOutcome.correct;
    final accent = review == null
        ? AppTheme.gold
        : correct
        ? AppTheme.positive
        : AppTheme.negative;
    final choices = switch (question) {
      CountRemainingQuiz() => question.choices.map(text.countChoice).toList(),
      MostLikelyQuiz() =>
        question.choices.map((target) => targetLabel(text, target)).toList(),
    };
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 32).clamp(0, double.infinity),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                color: AppTheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(color: accent, width: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        switch (review?.outcome) {
                          QuizOutcome.correct => text.quizCorrect,
                          QuizOutcome.incorrect => text.quizWrong,
                          QuizOutcome.timedOut => text.quizTimeout,
                          null => text.quizAlert,
                        },
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (review == null) ...[
                        LinearProgressIndicator(
                          color: AppTheme.negative,
                          value:
                              (milliseconds /
                                      session.quizDuration.inMilliseconds)
                                  .clamp(0, 1),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          text.quizTime((milliseconds / 1000).ceil()),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(switch (question) {
                          CountRemainingQuiz() => countQuestionLabel(
                            text,
                            question.target,
                          ),
                          MostLikelyQuiz() => text.mostLikelyQuestion,
                        }, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          question is CountRemainingQuiz
                              ? text.unseenHint
                              : text.likelihoodHint,
                        ),
                        const SizedBox(height: 12),
                        for (final start in [0, 2])
                          Row(
                            children: [
                              for (
                                var index = start;
                                index < start + 2;
                                index++
                              )
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: OutlinedButton(
                                      key: ValueKey('counting-choice-$index'),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 52),
                                      ),
                                      onPressed: () => controller.answer(index),
                                      child: Text(
                                        choices[index],
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ] else ...[
                        Text(text.correctAnswer(choices[question.answerIndex])),
                        if (!correct) ...[
                          Text(text.wrongHeart),
                          const SizedBox(height: 14),
                          Text(
                            text.reviewTitle,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (review.sightings.isEmpty) Text(text.reviewEmpty),
                          for (final sight in review.sightings)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Wrap(
                                spacing: 8,
                                children: [
                                  Text(
                                    cardLabel(text, sight.card),
                                    style: const TextStyle(
                                      color: AppTheme.gold,
                                    ),
                                  ),
                                  Text(switch (sight.source) {
                                    CardSightSource.startingHand =>
                                      text.reviewStarting,
                                    CardSightSource.playerDraw =>
                                      text.reviewDraw(sight.turn),
                                    CardSightSource.opponentDiscard =>
                                      text.reviewDiscard(sight.turn),
                                  }),
                                ],
                              ),
                            ),
                        ],
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: controller.continueRound,
                          child: Text(text.continueAction),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultPane extends StatelessWidget {
  const _ResultPane({required this.result});
  final CountingResult result;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                result.passed
                    ? Icons.emoji_events_outlined
                    : Icons.flag_outlined,
                size: 50,
                color: result.passed ? AppTheme.positive : AppTheme.gold,
              ),
              const SizedBox(height: 12),
              Text(
                result.passed ? text.stagePassed : text.stageTryAgain,
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var index = 0; index < 3; index++)
                      Icon(
                        index < result.stars ? Icons.star : Icons.star_border,
                        size: 32,
                        color: AppTheme.gold,
                      ),
                  ],
                ),
              ),
              Text(text.starsEarned(result.stars, 3)),
              const SizedBox(height: 8),
              Text(text.scoreValue(result.score)),
              const SizedBox(height: 12),
              Text(
                result.passed
                    ? text.resultPassedMessage
                    : text.resultRetryMessage,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(text.resultBack),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
