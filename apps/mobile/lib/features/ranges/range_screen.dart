import 'package:flutter/material.dart' hide Card;
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../counting/counting_controller.dart';
import '../counting/counting_progress.dart';
import '../shared/playing_card.dart';
import 'range_grid.dart';
import 'range_text.dart';

class RangeScreen extends StatefulWidget {
  const RangeScreen({
    super.key,
    required this.puzzle,
    required this.progress,
    required this.effect,
  });

  final RangePuzzle puzzle;
  final CountingProgressController progress;
  final CountingEffect effect;

  @override
  State<RangeScreen> createState() => _RangeScreenState();
}

class _RangeScreenState extends State<RangeScreen> {
  final _selection = <int>{};
  RangeReview? _review;

  void _paint(Set<int> cells, bool select) {
    if (_review != null ||
        !cells.any((cell) => _selection.contains(cell) != select)) {
      return;
    }
    setState(() {
      if (select) {
        _selection.addAll(cells);
      } else {
        _selection.removeAll(cells);
      }
    });
  }

  void _submit() {
    if (_review != null || _selection.isEmpty) return;
    final review = widget.puzzle.grade(HandRange.fromCells(_selection));
    setState(() => _review = review);
    widget.progress.recordRangeResult(widget.puzzle.stage, review.stars);
    widget.effect(
      review.stars >= 2 ? CountingCue.correct : CountingCue.incorrect,
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final puzzle = widget.puzzle;
    final review = _review;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(rangeStageLabel(text, puzzle.stage))),
      bottomNavigationBar: review == null
          ? SafeArea(
              top: false,
              child: Align(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: OverflowBar(
                      alignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(text.rangeSelected(_selection.length)),
                        TextButton(
                          onPressed: _selection.isEmpty
                              ? null
                              : () => setState(_selection.clear),
                          child: Text(text.rangeClear),
                        ),
                        FilledButton(
                          onPressed: _selection.isEmpty ? null : _submit,
                          child: Text(text.equityLock),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: [
                Text(
                  text.rangeTable(puzzle.seats),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppTheme.gold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(rangeScenario(text, puzzle.stage)),
                if (puzzle.board.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final card in puzzle.board)
                        PlayingCard(card: card, compact: true),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (review == null)
                  Text(text.rangePaintHint, style: theme.textTheme.bodySmall)
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      _Legend(
                        label: text.rangeMatched,
                        color: AppTheme.positive,
                      ),
                      _Legend(
                        label: text.rangeMissed,
                        color: AppTheme.positive,
                        outline: true,
                      ),
                      _Legend(label: text.rangeExtra, color: AppTheme.negative),
                    ],
                  ),
                const SizedBox(height: 8),
                RangeGrid(
                  selected: _selection,
                  onPaint: _paint,
                  review: review,
                ),
                const SizedBox(height: 8),
                if (review != null) ...[
                  Text(
                    text.rangeOverlap(
                      NumberFormat.decimalPercentPattern(
                        locale: text.localeName,
                        decimalDigits: 1,
                      ).format(review.overlap),
                    ),
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    text.rangeComboResults(
                      review.matchedCombos,
                      review.missedCombos,
                      review.extraCombos,
                    ),
                  ),
                  Text(text.starsEarned(review.stars, 3)),
                  Text(review.stars >= 2 ? text.rangePassed : text.rangeRetry),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(text.resultBack),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.label,
    required this.color,
    this.outline = false,
  });

  final String label;
  final Color color;
  final bool outline;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        height: 12,
        width: 12,
        decoration: BoxDecoration(
          color: outline ? null : color,
          border: Border.all(color: color),
        ),
      ),
      const SizedBox(width: 4),
      Text(label),
    ],
  );
}
