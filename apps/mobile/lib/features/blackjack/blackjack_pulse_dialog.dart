import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'blackjack_table_art.dart';

class BlackjackPulseDialog extends StatelessWidget {
  const BlackjackPulseDialog({
    super.key,
    required this.quiz,
    required this.onAnswer,
    this.hint,
  });

  final BlackjackPulse quiz;
  final BlackjackPulseReward Function(int, Duration) onAnswer;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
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
    return TablePulseDialog(
      title: odds ? text.bjOddsPulse : text.bjPulse,
      question: question,
      hint: hint,
      choices: [
        for (final choice in quiz.choices)
          (
            value: quiz.kind == BlackjackPulseKind.betSize
                ? text.bjBetUnits(choice)
                : choiceLabel(choice),
            caption:
                quiz.kind == BlackjackPulseKind.betSize &&
                    (choice == 1 || choice == 8)
                ? choiceLabel(choice)
                : null,
          ),
      ],
      correctIndex: quiz.choices.indexOf(quiz.answer),
      onAnswer: (index, elapsed) {
        final reward = onAnswer(quiz.choices[index], elapsed);
        return quiz.kind == BlackjackPulseKind.acesPlayed && reward.correct
            ? text.bjAcesCorrect(quiz.answer, quiz.acesLeft)
            : reward.correct
            ? text.bjCorrect
            : text.bjIncorrect(choiceLabel(quiz.answer));
      },
    );
  }
}

class TablePulseDialog extends StatefulWidget {
  const TablePulseDialog({
    super.key,
    required this.title,
    required this.question,
    this.hint,
    this.details,
    this.alignment = Alignment.center,
    required this.choices,
    required this.correctIndex,
    required this.onAnswer,
  });

  final String title;
  final String question;
  final String? hint;
  final Widget? details;
  final Alignment alignment;
  final List<({String value, String? caption})> choices;
  final int correctIndex;
  final String Function(int, Duration) onAnswer;

  @override
  State<TablePulseDialog> createState() => _TablePulseDialogState();
}

class _TablePulseDialogState extends State<TablePulseDialog> {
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
  String? _feedback;
  Timer? _continueTimer;

  void _choose(int index) {
    if (_selected != null) return;
    _elapsed.stop();
    final feedback = widget.onAnswer(index, _elapsed.elapsed);
    setState(() {
      _selected = index;
      _feedback = feedback;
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
    final numeric = NumberFormat.decimalPattern(text.localeName);
    final feedback = _feedback;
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
          child: Dialog.fullscreen(
            backgroundColor: Colors.transparent,
            child: SafeArea(
              child: Align(
                alignment: widget.alignment,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 22,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BannerPlate(
                          fill: AppTheme.ember,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 33,
                              vertical: 7,
                            ),
                            child: Text(
                              widget.title,
                              style: AppTheme.display.copyWith(
                                fontSize: 35,
                                color: AppTheme.cardIvory,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          widget.question,
                          textAlign: TextAlign.center,
                          style: AppTheme.display.copyWith(
                            fontSize: 24,
                            color: AppTheme.cardIvory,
                          ),
                        ),
                        if (widget.hint case final hint?) Text(hint),
                        if (widget.details case final details?)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: details,
                          ),
                        const SizedBox(height: 28),
                        Row(
                          spacing: 7,
                          children: [
                            for (final (i, choice) in widget.choices.indexed)
                              Expanded(
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    begin:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? 1
                                        : 0,
                                    end: 1,
                                  ),
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : Duration(milliseconds: 240 + i * 65),
                                  builder: (_, elapsed, child) {
                                    final delay = i * .15;
                                    final t = Curves.easeOutCubic.transform(
                                      ((elapsed - delay) / (1 - delay)).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                    );
                                    return Transform.translate(
                                      offset: Offset(0, (1 - t) * 56),
                                      child: Opacity(opacity: t, child: child),
                                    );
                                  },
                                  child: _AnswerCard(
                                    label: text.bjChoice(
                                      i + 1,
                                      choice.caption == null
                                          ? choice.value
                                          : '${choice.value} · ${choice.caption}',
                                    ),
                                    keyHint: numeric.format(i + 1),
                                    value: choice.value,
                                    caption: choice.caption,
                                    onPressed: _selected == null
                                        ? () => _choose(i)
                                        : null,
                                    result: _selected == null
                                        ? null
                                        : i == widget.correctIndex
                                        ? AppTheme.positive
                                        : i == _selected
                                        ? AppTheme.negative
                                        : null,
                                    chosen: i == _selected,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 81,
                          child: feedback == null
                              ? null
                              : Column(
                                  children: [
                                    Semantics(
                                      liveRegion: true,
                                      child: SizedBox(
                                        width: double.infinity,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(feedback),
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _close,
                                      child: Text(text.bjContinue),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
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

class _AnswerCard extends StatefulWidget {
  const _AnswerCard({
    required this.label,
    required this.keyHint,
    required this.value,
    required this.caption,
    required this.onPressed,
    required this.result,
    required this.chosen,
  });

  final String label;
  final String keyHint;
  final String value;
  final String? caption;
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
    return Semantics(
      label: widget.label,
      button: true,
      enabled: widget.onPressed != null,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: MouseRegion(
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
            offset: raised && !reduced
                ? Offset(0, widget.chosen ? -.14 : -.075)
                : Offset.zero,
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 130),
            child: AnimatedScale(
              scale: raised && !reduced ? 1.085 : 1,
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 140),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 145),
                    shape: BeveledRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    side: BorderSide(
                      color: result ?? AppTheme.cardBrass,
                      width: 3,
                    ),
                  ),
                  child: SizedBox(
                    height: 126,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          top: 0,
                          left: 1,
                          child: BannerPlate(
                            fill: AppTheme.cardInk,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1,
                              ),
                              child: Text(
                                widget.keyHint,
                                style: AppTheme.display.copyWith(
                                  color: AppTheme.cardIvory,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 32,
                          child: Text(
                            '✦',
                            style: TextStyle(
                              color: Colors.black26,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 17),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              widget.value,
                              style: AppTheme.display.copyWith(fontSize: 43),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 4,
                          left: 0,
                          right: 0,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              widget.caption ?? '◆',
                              style: AppTheme.display.copyWith(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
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
