import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:poker_engine/poker_engine.dart' as engine;

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../counting/counting_progress.dart';
import '../shared/card_text.dart';
import '../shared/playing_card.dart';
import 'equity_controller.dart';
import 'equity_text.dart';

class EquityScreen extends StatefulWidget {
  const EquityScreen({
    super.key,
    required this.puzzles,
    required this.mode,
    required this.progress,
  });

  final List<engine.EquityPuzzle> puzzles;
  final EquityMode mode;
  final CountingProgressController progress;

  @override
  State<EquityScreen> createState() => _EquityScreenState();
}

class _EquityScreenState extends State<EquityScreen> {
  late final _controller = EquityController(
    puzzles: widget.puzzles,
    progress: widget.progress,
    mode: widget.mode,
    tick: () {
      if (!kIsWeb) HapticFeedback.selectionClick();
    },
  );
  final _scroll = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _next() {
    _controller.advance();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final puzzle = _controller.puzzle;
        final answer = _controller.answer;
        final total = _controller.session.puzzles.length;
        return Scaffold(
          appBar: AppBar(
            title: Text(equityStageLabel(text, puzzle.stage)),
            actions: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: Text(text.equityProgress(_controller.index + 1, total)),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: _controller.finished
                    ? _EquityResult(session: _controller.session)
                    : Column(
                        children: [
                          Expanded(
                            child: ListView(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                              children: [
                                if (_controller.mode == EquityMode.practice)
                                  Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Chip(
                                      avatar: const Icon(
                                        Icons.lightbulb_outline,
                                        size: 17,
                                        color: AppTheme.gold,
                                      ),
                                      label: Text(
                                        text.equityHud(
                                          equityStreetLabel(text, puzzle),
                                          puzzle.explanation.unseen,
                                        ),
                                      ),
                                    ),
                                  ),
                                _CardLine(
                                  label: text.equityBoard,
                                  cards: puzzle.board,
                                  total: 5,
                                ),
                                _CardLine(
                                  label: text.equityHero,
                                  cards: puzzle.hero,
                                ),
                                if (puzzle.opponent case final opponent?)
                                  _CardLine(
                                    label: text.equityOpponent,
                                    cards: opponent,
                                  ),
                                const SizedBox(height: 10),
                                const Divider(),
                                const SizedBox(height: 8),
                                Text(
                                  equityQuestionLabel(text, puzzle),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 10),
                                _EquityInput(controller: _controller),
                                AnimatedSwitcher(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 280),
                                  transitionBuilder: (child, animation) =>
                                      SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0, .16),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: FadeTransition(
                                          opacity: animation,
                                          child: child,
                                        ),
                                      ),
                                  child: answer == null
                                      ? const SizedBox.shrink()
                                      : _Explanation(
                                          key: ValueKey(_controller.index),
                                          puzzle: puzzle,
                                          answer: answer,
                                        ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                            child: SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: answer == null
                                    ? _controller.lock
                                    : _next,
                                child: Text(
                                  answer == null
                                      ? text.equityLock
                                      : _controller.session.complete
                                      ? text.equitySeeResult
                                      : text.equityNext,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CardLine extends StatelessWidget {
  const _CardLine({required this.label, required this.cards, this.total});
  final String label;
  final List<engine.Card> cards;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final card in cards) PlayingCard(card: card, compact: true),
              for (var i = cards.length; i < (total ?? cards.length); i++)
                Semantics(
                  label: text.equityUnknownCard,
                  child: Container(
                    width: 48,
                    height: 60,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.help_outline, size: 16),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EquityInput extends StatelessWidget {
  const _EquityInput({required this.controller});
  final EquityController controller;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final answer = controller.answer;
    final guess = controller.guess;
    final count = controller.countsOuts;
    final guessLabel = count
        ? text.equityOutsValue(guess.toInt())
        : percentLabel(text, guess);
    if (answer != null) {
      final exact = controller.puzzle.exactAnswer;
      return Column(
        children: [
          if (!count) _AnswerPins(guess: guess, exact: exact),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              Text(
                text.equityYourAnswer(guessLabel),
                style: const TextStyle(color: AppTheme.gold),
              ),
              Text(
                text.equityExactAnswer(
                  count
                      ? text.equityOutsValue(exact.toInt())
                      : percentLabel(text, exact, decimals: 2),
                ),
                style: const TextStyle(color: AppTheme.positive),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      );
    }

    final controls = [
      OutlinedButton(
        onPressed: guess <= 0
            ? null
            : () => controller.setGuess((guess * 10 - 10).round() / 10),
        child: count
            ? Tooltip(
                message: text.equityDecreaseOuts,
                child: const Icon(Icons.remove),
              )
            : Text(text.equityDecrease),
      ),
      if (count)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            guessLabel,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
      OutlinedButton(
        onPressed: guess >= controller.maximum
            ? null
            : () => controller.setGuess((guess * 10 + 10).round() / 10),
        child: count
            ? Tooltip(
                message: text.equityIncreaseOuts,
                child: const Icon(Icons.add),
              )
            : Text(text.equityIncrease),
      ),
    ];
    return Column(
      children: [
        if (!count) ...[
          Text(
            guessLabel,
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(color: AppTheme.gold),
          ),
          Slider(
            min: 0,
            max: 100,
            divisions: 1000,
            value: guess,
            semanticFormatterCallback: (value) => percentLabel(text, value),
            onChanged: (value) =>
                controller.setGuess((value * 10).round() / 10),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(percentLabel(text, 0, decimals: 0)),
              Text(percentLabel(text, 100, decimals: 0)),
            ],
          ),
        ],
        Wrap(alignment: WrapAlignment.center, spacing: 12, children: controls),
      ],
    );
  }
}

class _AnswerPins extends StatelessWidget {
  const _AnswerPins({required this.guess, required this.exact});
  final double guess, exact;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: SizedBox(
        height: 42,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional(guess / 50 - 1, -1),
              child: const Icon(
                Icons.arrow_drop_down,
                size: 30,
                color: AppTheme.gold,
              ),
            ),
            Align(
              alignment: AlignmentDirectional(exact / 50 - 1, 1),
              child: const Icon(
                Icons.arrow_drop_up,
                size: 30,
                color: AppTheme.positive,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Explanation extends StatelessWidget {
  const _Explanation({super.key, required this.puzzle, required this.answer});
  final engine.EquityPuzzle puzzle;
  final engine.PuzzleAnswer answer;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final data = puzzle.explanation;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text.equityGrade(gradeLabel(text, answer.grade)),
              style: theme.textTheme.titleMedium?.copyWith(
                color: answer.grade.losesHeart
                    ? AppTheme.negative
                    : AppTheme.positive,
              ),
            ),
            if (answer.grade.losesHeart) Text(text.equityEnergyHint),
            const SizedBox(height: 6),
            Text(text.equityExplanation, style: theme.textTheme.titleSmall),
            Text(equityFormula(text, puzzle)),
            if (puzzle.question != engine.EquityQuestion.equityVsKnown &&
                puzzle.question != engine.EquityQuestion.outsCount)
              Text(
                text.equityRuleEstimate(
                  data.draws * 2,
                  data.outCount,
                  percentLabel(text, data.ruleEstimate * 100, decimals: 0),
                ),
              ),
            const SizedBox(height: 6),
            if (data.outs.isEmpty)
              Text(text.equityZeroOuts)
            else ...[
              Text(
                text.equityGroups(
                  data.countIn(engine.DrawGroup.straight),
                  data.countIn(engine.DrawGroup.flush),
                  data.countIn(engine.DrawGroup.both),
                ),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                title: Text(text.equityViewOuts),
                children: [
                  for (final out in data.outs)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        out.dirty
                            ? text.equityDirtyCard(cardLabel(text, out.card))
                            : cardLabel(text, out.card),
                        style: out.dirty
                            ? const TextStyle(color: AppTheme.negative)
                            : null,
                      ),
                    ),
                ],
              ),
            ],
            if (data.dirtyCount > 0) Text(text.equityDirtyNote),
          ],
        ),
      ),
    );
  }
}

class _EquityResult extends StatelessWidget {
  const _EquityResult({required this.session});
  final engine.EquityTrainingSession session;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final grade = session.result!;
    final top = session.answers
        .where((answer) => answer.grade == engine.PuzzleGrade.s)
        .length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            grade.losesHeart
                ? Icons.flag_outlined
                : Icons.emoji_events_outlined,
            size: 52,
            color: grade.losesHeart ? AppTheme.gold : AppTheme.positive,
          ),
          const SizedBox(height: 14),
          Text(
            text.equityResultTitle,
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            text.equityGrade(gradeLabel(text, grade)),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Icon(
                    i < grade.stars ? Icons.star : Icons.star_border,
                    size: 30,
                    color: AppTheme.gold,
                  ),
              ],
            ),
          ),
          Text(text.starsEarned(grade.stars, 3)),
          const SizedBox(height: 12),
          Text(
            text.equityResultBreakdown(top, session.puzzles.length),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(text.resultBack),
          ),
        ],
      ),
    );
  }
}
