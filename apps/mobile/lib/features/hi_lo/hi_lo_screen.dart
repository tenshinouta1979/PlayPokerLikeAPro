import 'dart:async';

import 'package:flutter/material.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../counting/counting_controller.dart';
import '../counting/counting_progress.dart';
import '../shared/playing_card.dart';

class HiLoScreen extends StatefulWidget {
  const HiLoScreen({
    super.key,
    required this.stage,
    required this.progress,
    required this.effect,
  });

  final HiLoStage stage;
  final CountingProgressController progress;
  final CountingEffect effect;

  @override
  State<HiLoScreen> createState() => _HiLoScreenState();
}

class _HiLoScreenState extends State<HiLoScreen> {
  static const _dealInterval = Duration(milliseconds: 650);
  late final _session = HiLoSession(widget.stage, clock: widget.progress.clock);
  Timer? _timer;
  bool _started = false;
  int? _guess;

  void _deal() {
    _started = true;
    _guess = null;
    _nextCard();
    _timer = Timer.periodic(_dealInterval, (_) => _nextCard());
  }

  void _nextCard() {
    setState(_session.deal);
    if (_session.phase == HiLoPhase.question) {
      widget.effect(CountingCue.quiz);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (_session.expireQuestion()) {
          _review();
        } else {
          setState(() {});
        }
      });
    } else {
      widget.effect(CountingCue.draw);
    }
  }

  void _submit() {
    final guess = _guess;
    if (guess == null || _session.phase != HiLoPhase.question) return;
    _session.submit(guess);
    _review();
  }

  void _review() {
    _timer?.cancel();
    final correct = _session.outcome == HiLoOutcome.correct;
    if (!correct) widget.progress.spendHeart();
    widget.effect(correct ? CountingCue.correct : CountingCue.incorrect);
    setState(() {});
  }

  void _continue() {
    setState(() {
      _session.continueAfterReview(
        outOfHearts: widget.progress.energy.hearts == 0,
      );
    });
    if (_session.phase == HiLoPhase.complete) {
      widget.progress.recordHiLoResult(widget.stage, _session.stars);
    } else {
      _deal();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final phase = _session.phase;
    final trueCount = _session.question == HiLoQuestion.trueCount;
    return Scaffold(
      appBar: AppBar(title: Text(text.hiLoDecks(widget.stage.deckCount))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (phase != HiLoPhase.complete) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          text.hiLoCheckpoint(
                            _session.checkpoint,
                            HiLoSession.checkpointCount,
                          ),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          text.heartCount(
                            widget.progress.energy.hearts,
                            EnergyMeter.maximum,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(text.hiLoRemaining(_session.remaining)),
                  const SizedBox(height: 24),
                ],
                if (!_started) ...[
                  Text(text.chapterThree, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  Text(text.hiLoRules),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _deal, child: Text(text.hiLoStart)),
                ] else
                  ...switch (phase) {
                    HiLoPhase.dealing => [
                      Center(child: PlayingCard(card: _session.visibleCard)),
                      const SizedBox(height: 16),
                      Text(text.hiLoKeepCount, textAlign: TextAlign.center),
                    ],
                    HiLoPhase.question => [
                      Text(
                        trueCount
                            ? text.hiLoTrueQuestion
                            : text.hiLoRunningQuestion,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        text.quizTime(
                          (_session.timeRemaining.inMilliseconds / 1000).ceil(),
                        ),
                        style: const TextStyle(color: AppTheme.gold),
                      ),
                      if (trueCount) ...[
                        const SizedBox(height: 8),
                        Text(text.hiLoTrueHint),
                      ],
                      const SizedBox(height: 16),
                      TextField(
                        decoration: InputDecoration(
                          labelText: text.hiLoYourCount,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                        ),
                        onChanged: (value) => setState(
                          () => _guess = int.tryParse(value.trim(), radix: 10),
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _guess == null ? null : _submit,
                        child: Text(text.equityLock),
                      ),
                    ],
                    HiLoPhase.review => [
                      Text(
                        switch (_session.outcome!) {
                          HiLoOutcome.correct => text.quizCorrect,
                          HiLoOutcome.incorrect => text.quizWrong,
                          HiLoOutcome.timedOut => text.quizTimeout,
                        },
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: _session.outcome == HiLoOutcome.correct
                              ? AppTheme.positive
                              : AppTheme.negative,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(text.correctAnswer(_session.answer.toString())),
                      if (trueCount)
                        Text(
                          text.hiLoTrueReview(
                            _session.runningCount!,
                            _session.remaining,
                          ),
                        ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _continue,
                        child: Text(text.continueAction),
                      ),
                    ],
                    HiLoPhase.complete => [
                      Text(
                        text.hiLoResult,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        text.hiLoScore(
                          _session.correct,
                          HiLoSession.checkpointCount,
                        ),
                      ),
                      Text(text.starsEarned(_session.stars, 3)),
                      const SizedBox(height: 8),
                      Text(
                        _session.stars >= 2 ? text.hiLoPassed : text.hiLoRetry,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(text.resultBack),
                      ),
                    ],
                  },
              ],
            ),
          ),
        ),
      ),
    );
  }
}
