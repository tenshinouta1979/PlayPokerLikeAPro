import 'dart:async';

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
            title: Text(odds ? text.bjOddsPulse : text.bjPulse),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(question),
                    const SizedBox(height: 12),
                    for (var i = 0; i < quiz.choices.length; i++) ...[
                      FilledButton.tonal(
                        onPressed: reward == null ? () => _choose(i) : null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          disabledBackgroundColor: reward == null
                              ? null
                              : quiz.choices[i] == quiz.answer
                              ? AppTheme.positive
                              : quiz.choices[i] == _selected
                              ? AppTheme.negative
                              : null,
                          disabledForegroundColor:
                              reward != null &&
                                  (quiz.choices[i] == quiz.answer ||
                                      quiz.choices[i] == _selected)
                              ? Colors.black
                              : null,
                        ),
                        child: Text(
                          text.bjChoice(i + 1, choiceLabel(quiz.choices[i])),
                        ),
                      ),
                      if (i < quiz.choices.length - 1)
                        const SizedBox(height: 6),
                    ],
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
