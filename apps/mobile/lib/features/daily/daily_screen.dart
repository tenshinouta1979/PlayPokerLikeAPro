import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart' as engine;

import '../../data/daily_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../equity/equity_text.dart';
import '../shared/playing_card.dart';

class DailyScreen extends StatefulWidget {
  const DailyScreen({super.key, required this.repository, required this.daily});

  final DailyRepository repository;
  final DailyPuzzle daily;

  @override
  State<DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends State<DailyScreen> {
  late DailyPuzzle _daily = widget.daily;
  final _timer = Stopwatch()..start();
  double _guess = 0;
  bool _saving = false;
  bool _failed = false;

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final result = await widget.repository.submit(
        _daily,
        _guess,
        _timer.elapsed,
      );
      if (mounted) setState(() => _daily = result);
    } on Exception {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final puzzle = _daily.puzzle;
    final attempt = _daily.attempt;
    final stats = _daily.stats;
    final countsOuts = puzzle.question == engine.EquityQuestion.outsCount;
    String answer(double value) => countsOuts
        ? text.equityOutsValue(value.toInt())
        : percentLabel(text, value);
    String seconds(num ms) => NumberFormat.decimalPatternDigits(
      locale: text.localeName,
      decimalDigits: 1,
    ).format(ms / 1000);

    return Scaffold(
      appBar: AppBar(title: Text(text.dailyTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  equityQuestionLabel(text, puzzle),
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 14),
                for (final (label, cards) in [
                  (text.equityBoard, puzzle.board),
                  (text.equityHero, puzzle.hero),
                  if (puzzle.opponent case final opponent?)
                    (text.equityOpponent, opponent),
                ]) ...[
                  Text(label, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final card in cards)
                        PlayingCard(card: card, compact: true),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (attempt == null) ...[
                  Text(
                    answer(_guess),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: AppTheme.gold,
                    ),
                  ),
                  if (countsOuts)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: text.equityDecreaseOuts,
                          onPressed: _saving || _guess == 0
                              ? null
                              : () => setState(() => _guess--),
                          icon: const Icon(Icons.remove),
                        ),
                        IconButton(
                          tooltip: text.equityIncreaseOuts,
                          onPressed:
                              _saving || _guess >= puzzle.explanation.unseen
                              ? null
                              : () => setState(() => _guess++),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    )
                  else
                    Slider(
                      max: 100,
                      divisions: 1000,
                      value: _guess,
                      semanticFormatterCallback: answer,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _guess = value),
                    ),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(text.equityLock),
                  ),
                  if (_failed) Text(text.dailySubmitError),
                ] else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            attempt.correct
                                ? text.dailyCorrect
                                : text.dailyIncorrect,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: attempt.correct
                                  ? AppTheme.positive
                                  : AppTheme.negative,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(text.dailyYourAnswer(answer(attempt.guess))),
                          Text(text.dailyAnswer(answer(puzzle.exactAnswer))),
                          Text(equityFormula(text, puzzle)),
                          const SizedBox(height: 12),
                          Text(text.dailyYourTime(seconds(attempt.elapsedMs))),
                          Text(
                            stats == null
                                ? text.dailyNoStats
                                : text.dailyCommunityRate(
                                    percentLabel(
                                      text,
                                      stats.correctRate,
                                      decimals: 0,
                                    ),
                                  ),
                          ),
                          if (stats?.averageCorrectMs case final average?)
                            Text(text.dailyCommunityTime(seconds(average))),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
