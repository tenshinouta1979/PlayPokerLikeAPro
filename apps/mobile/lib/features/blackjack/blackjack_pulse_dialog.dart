import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';

class BlackjackPulseDialog extends StatefulWidget {
  const BlackjackPulseDialog({
    super.key,
    required this.quiz,
    required this.onAnswer,
  });

  final BlackjackPulse quiz;
  final BlackjackPulseReward Function(int, Duration) onAnswer;

  @override
  State<BlackjackPulseDialog> createState() => _BlackjackPulseDialogState();
}

class _BlackjackPulseDialogState extends State<BlackjackPulseDialog> {
  static const _keys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
  ];
  static const _numpad = [
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
  ];
  final _elapsed = Stopwatch()..start();
  int? _selected;
  BlackjackPulseReward? _reward;
  Timer? _continueTimer;

  void _choose(int index) {
    if (_selected != null) return;
    _elapsed.stop();
    final value = widget.quiz.choices[index];
    final reward = widget.onAnswer(value, _elapsed.elapsed);
    setState(() {
      _selected = value;
      _reward = reward;
    });
    _continueTimer = Timer(const Duration(milliseconds: 1400), _close);
  }

  void _close() {
    _continueTimer?.cancel();
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _continueTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final quiz = widget.quiz;
    final reward = _reward;
    final numeric = NumberFormat.decimalPattern(text.localeName);
    final percent = NumberFormat.percentPattern(text.localeName);
    final odds =
        quiz.kind == BlackjackPulseKind.bustChance ||
        quiz.kind == BlackjackPulseKind.tenChance;
    final signed =
        quiz.kind == BlackjackPulseKind.running ||
        quiz.kind == BlackjackPulseKind.trueCount;
    String choiceLabel(int value) => quiz.kind == BlackjackPulseKind.betSize
        ? switch (value) {
            1 => text.bjMinBet,
            8 => text.bjMaxBet,
            _ => text.bjBetUnits(value),
          }
        : odds
        ? text.bjApproxPercent(percent.format(value / 100))
        : '${signed && value > 0 ? '+' : ''}${numeric.format(value)}';
    final question = switch (quiz.kind) {
      BlackjackPulseKind.acesPlayed => text.bjAskAces,
      BlackjackPulseKind.tensPlayed => text.bjAskTensPlayed,
      BlackjackPulseKind.tensLeft => text.bjAskTensLeft,
      BlackjackPulseKind.running => text.bjAskRunning,
      BlackjackPulseKind.trueCount => text.bjAskTrue(
        NumberFormat('0.0', text.localeName).format(quiz.remainingDecks),
        quiz.remainingCards,
      ),
      BlackjackPulseKind.bustChance => text.bjAskBust(quiz.playerTotal!),
      BlackjackPulseKind.tenChance => text.bjAskNextTen,
      BlackjackPulseKind.betSize => text.bjAskBetSize(
        (quiz.scenarioCount! > 0 ? '+' : '') +
            numeric.format(quiz.scenarioCount),
      ),
    };
    final feedback = reward == null
        ? null
        : quiz.kind == BlackjackPulseKind.acesPlayed && reward.correct
        ? text.bjAcesCorrect(quiz.answer, quiz.acesLeft)
        : reward.correct
        ? text.bjCorrect
        : text.bjIncorrect(choiceLabel(quiz.answer));
    return PopScope(
      canPop: false,
      child: CallbackShortcuts(
        bindings: {
          for (var i = 0; i < _keys.length; i++) ...{
            SingleActivator(_keys[i], includeRepeats: false): () => _choose(i),
            SingleActivator(_numpad[i], includeRepeats: false): () =>
                _choose(i),
          },
        },
        child: Focus(
          autofocus: true,
          child: AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 24,
            ),
            contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            backgroundColor: AppTheme.tableShadow,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppTheme.cardBrass, width: 2),
            ),
            title: Text(odds ? text.bjOddsPulse : text.bjPulse),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(question),
                    const SizedBox(height: 12),
                    Row(
                      spacing: 6,
                      children: [
                        for (final (i, choice) in quiz.choices.indexed)
                          Expanded(
                            child: _AnswerCard(
                              label: text.bjChoice(i + 1, choiceLabel(choice)),
                              onPressed: reward == null
                                  ? () => _choose(i)
                                  : null,
                              result: reward == null
                                  ? null
                                  : choice == quiz.answer
                                  ? AppTheme.positive
                                  : choice == _selected
                                  ? AppTheme.negative
                                  : null,
                              chosen: choice == _selected,
                            ),
                          ),
                      ],
                    ),
                    if (feedback != null) ...[
                      const SizedBox(height: 8),
                      Semantics(liveRegion: true, child: Text(feedback)),
                      TextButton(
                        onPressed: _close,
                        child: Text(text.bjContinue),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerCard extends StatefulWidget {
  const _AnswerCard({
    required this.label,
    required this.onPressed,
    required this.result,
    required this.chosen,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color? result;
  final bool chosen;

  @override
  State<_AnswerCard> createState() => _AnswerCardState();
}

class _AnswerCardState extends State<_AnswerCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final result = widget.result;
    final raised =
        widget.onPressed != null && _hovered ||
        widget.chosen && result == AppTheme.positive;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: TweenAnimationBuilder<double>(
        key: ValueKey(result),
        tween: Tween(
          begin: result == AppTheme.negative && !reduced ? 0 : 1,
          end: 1,
        ),
        duration: reduced ? Duration.zero : const Duration(milliseconds: 270),
        builder: (_, t, child) => Transform.translate(
          offset: Offset(math.sin(t * math.pi * 6) * (1 - t) * 5, 0),
          child: child,
        ),
        child: AnimatedSlide(
          offset: raised && !reduced ? const Offset(0, -.055) : Offset.zero,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 130),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              boxShadow: [
                if (result != null)
                  BoxShadow(
                    color: result.withValues(alpha: .55),
                    blurRadius: 9,
                  ),
              ],
            ),
            child: FilledButton.tonal(
              onPressed: widget.onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.cardPaper,
                foregroundColor: AppTheme.cardInk,
                disabledBackgroundColor: result ?? AppTheme.tableFelt,
                disabledForegroundColor: result == null
                    ? AppTheme.cardIvory
                    : AppTheme.cardInk,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                minimumSize: const Size(0, 94),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
                side: BorderSide(color: result ?? AppTheme.cardBrass, width: 2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(
                    child: Text('✦', style: TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
