import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';

enum _Mark { neutral, selected, matched, missed, extra }

class RangeGrid extends StatefulWidget {
  const RangeGrid({
    super.key,
    required this.selected,
    this.onPaint,
    this.review,
    this.cellAccent,
  });

  final Set<int> selected;
  final void Function(Set<int> cells, bool select)? onPaint;
  final RangeReview? review;
  final (Color, String) Function(int cell)? cellAccent;

  @override
  State<RangeGrid> createState() => _RangeGridState();
}

class _RangeGridState extends State<RangeGrid> {
  int? _pointer;
  Offset? _last;
  bool _select = true;

  int? _cellAt(Offset position, double side) {
    if (!(Offset.zero & Size.square(side)).contains(position)) return null;
    final size = side / 13;
    return (position.dy / size).floor() * 13 + (position.dx / size).floor();
  }

  void _down(PointerDownEvent event, double side) {
    if (_pointer != null || event.buttons != kPrimaryButton) return;
    final cell = _cellAt(event.localPosition, side);
    if (cell == null) return;
    _pointer = event.pointer;
    _last = event.localPosition;
    _select = !widget.selected.contains(cell);
    widget.onPaint?.call({cell}, _select);
  }

  void _move(PointerMoveEvent event, double side) {
    if (_pointer != event.pointer) return;
    final end = event.localPosition;
    final start = _last ?? end;
    final delta = end - start;
    final steps = math.max(
      1,
      (math.max(delta.dx.abs(), delta.dy.abs()) / (side / 52)).ceil(),
    );
    final cells = <int>{
      for (var step = 0; step <= steps; step++)
        ?_cellAt(start + delta * (step / steps), side),
    };
    _last = _cellAt(end, side) == null ? null : end;
    if (cells.isNotEmpty) widget.onPaint?.call(cells, _select);
  }

  void _end(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    _last = null;
  }

  _Mark _mark(int cell) {
    final review = widget.review;
    if (review == null) {
      return widget.selected.contains(cell) ? _Mark.selected : _Mark.neutral;
    }
    if (review.matched.contains(cell)) return _Mark.matched;
    if (review.missed.contains(cell)) return _Mark.missed;
    if (review.extra.contains(cell)) return _Mark.extra;
    return _Mark.neutral;
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final text = AppLocalizations.of(context);
        final editable = widget.review == null && widget.onPaint != null;
        final side = constraints.maxWidth;
        final matrix = Column(
          children: [
            for (var row = 0; row < 13; row++)
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var column = 0; column < 13; column++)
                      Expanded(child: _tile(text, row * 13 + column, editable)),
                  ],
                ),
              ),
          ],
        );
        if (!editable) return matrix;
        return RawGestureDetector(
          gestures: {
            EagerGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                  EagerGestureRecognizer.new,
                  (_) {},
                ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) => _down(event, side),
            onPointerMove: (event) => _move(event, side),
            onPointerUp: _end,
            onPointerCancel: _end,
            child: matrix,
          ),
        );
      },
    ),
  );

  Widget _tile(AppLocalizations text, int cell, bool editable) {
    final label = HandRange.notationForCell(cell);
    final mark = _mark(cell);
    final accent = widget.cellAccent?.call(cell);
    final (fill, outline, foreground, status) = accent != null
        ? (
            Color.alphaBlend(accent.$1.withValues(alpha: .2), AppTheme.surface),
            AppTheme.background,
            accent.$1,
            accent.$2,
          )
        : switch (mark) {
            _Mark.neutral => (
              AppTheme.surface,
              AppTheme.background,
              Colors.white,
              null,
            ),
            _Mark.selected => (
              AppTheme.gold,
              AppTheme.background,
              AppTheme.background,
              null,
            ),
            _Mark.matched => (
              AppTheme.positive,
              AppTheme.background,
              AppTheme.background,
              text.rangeMatched,
            ),
            _Mark.missed => (
              AppTheme.background,
              AppTheme.positive,
              Colors.white,
              text.rangeMissed,
            ),
            _Mark.extra => (
              AppTheme.negative,
              AppTheme.background,
              AppTheme.background,
              text.rangeExtra,
            ),
          };
    return Semantics(
      label: status == null ? label : text.rangeCellStatus(label, status),
      button: editable,
      selected: editable ? mark == _Mark.selected : null,
      onTap: editable
          ? () => widget.onPaint?.call({cell}, !widget.selected.contains(cell))
          : null,
      excludeSemantics: true,
      child: DecoratedBox(
        key: ValueKey(label),
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(
            color: outline,
            width: mark == _Mark.missed ? 1.2 : .5,
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(fontSize: 11, height: 1, color: foreground),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
