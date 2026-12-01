import 'dart:math' as math;

import 'package:flutter/material.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../shared/card_text.dart';

class BlackjackCard extends StatelessWidget {
  const BlackjackCard({super.key, this.card, this.width = 54});

  final Card? card;
  final double width;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final suit = switch (card?.suit) {
      Suit.spades => '♠',
      Suit.hearts => '♥',
      Suit.diamonds => '♦',
      Suit.clubs => '♣',
      null => '✦',
    };
    final ink = switch (card?.suit) {
      Suit.hearts || Suit.diamonds => AppTheme.cardRed,
      null => AppTheme.cardBrass,
      _ => AppTheme.cardInk,
    };
    return Semantics(
      label: card == null ? text.hiddenCard : cardLabel(text, card!),
      excludeSemantics: true,
      child: RepaintBoundary(
        child: Container(
          width: width,
          height: width * 1.34,
          padding: EdgeInsets.all(width * .085),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.cardIvory,
                AppTheme.cardBrass,
                AppTheme.cardInk,
              ],
              stops: [0, .42, 1],
            ),
            border: Border.all(color: AppTheme.tableShadow),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                offset: Offset(0, 4),
                blurRadius: 3,
              ),
            ],
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: ink.withValues(alpha: .65)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: card == null
                    ? const [AppTheme.tableFelt, AppTheme.cardInk]
                    : const [AppTheme.cardIvory, AppTheme.cardPaper],
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(child: CustomPaint(painter: _Etching(ink))),
                if (card != null)
                  Positioned(
                    top: 1,
                    left: 3,
                    child: Text(
                      card!.rank == Rank.ten ? '10' : card!.rank.symbol,
                      style: TextStyle(
                        color: ink,
                        fontSize: width * .27,
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                  ),
                Text(
                  suit,
                  style: TextStyle(
                    color: ink,
                    fontSize: width * .47,
                    height: 1,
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

class _Etching extends CustomPainter {
  const _Etching(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = ink.withValues(alpha: .28)
      ..style = PaintingStyle.stroke;
    final center = size.center(Offset.zero);
    final path = Path()
      ..moveTo(center.dx, size.height * .12)
      ..lineTo(size.width * .9, center.dy)
      ..lineTo(center.dx, size.height * .88)
      ..lineTo(size.width * .1, center.dy)
      ..close();
    canvas.drawPath(path, pen);
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: size.width * .62,
        height: size.height * .57,
      ),
      pen,
    );
  }

  @override
  bool shouldRepaint(_Etching oldDelegate) => ink != oldDelegate.ink;
}

class TableCardMotion extends StatefulWidget {
  const TableCardMotion({
    super.key,
    required this.card,
    required this.angle,
    required this.lift,
    required this.origin,
    required this.interactive,
  });

  final Card? card;
  final double angle;
  final double lift;
  final Offset origin;
  final bool interactive;

  @override
  State<TableCardMotion> createState() => _TableCardMotionState();
}

class _TableCardMotionState extends State<TableCardMotion>
    with SingleTickerProviderStateMixin {
  late final _arrival = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 235),
  );
  bool _raised = false;
  bool _flipping = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _arrival.value = 1;
    } else if (_arrival.isDismissed) {
      _arrival.forward();
    }
  }

  @override
  void didUpdateWidget(TableCardMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card == null &&
        widget.card != null &&
        !MediaQuery.disableAnimationsOf(context)) {
      _flipping = true;
      _arrival.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
  }

  void _raise(bool value) {
    if (_raised != value) setState(() => _raised = value);
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 145);
    final card = BlackjackCard(card: widget.card);
    return MouseRegion(
      onEnter: widget.interactive ? (_) => _raise(true) : null,
      onExit: widget.interactive ? (_) => _raise(false) : null,
      child: GestureDetector(
        onTapDown: widget.interactive ? (_) => _raise(true) : null,
        onTapUp: widget.interactive ? (_) => _raise(false) : null,
        onTapCancel: widget.interactive ? () => _raise(false) : null,
        child: AnimatedSlide(
          offset: Offset(0, _raised ? -.19 : widget.lift),
          duration: duration,
          child: AnimatedScale(
            scale: _raised ? 1.12 : 1,
            duration: duration,
            child: AnimatedRotation(
              turns: _raised ? 0 : widget.angle,
              duration: duration,
              child: AnimatedBuilder(
                animation: _arrival,
                child: card,
                builder: (_, child) {
                  if (_flipping && !_arrival.isCompleted) {
                    final t = _arrival.value;
                    return Transform.scale(
                      scaleX: math.max(.025, math.cos(t * math.pi).abs()),
                      child: t < .5 ? const BlackjackCard() : child,
                    );
                  }
                  final remaining =
                      1 - Curves.easeOutCubic.transform(_arrival.value);
                  return Transform.translate(
                    offset: widget.origin * remaining,
                    child: Transform.rotate(
                      angle: -.42 * remaining,
                      child: child,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TablePile extends StatelessWidget {
  const TablePile({super.key, required this.label, this.filled = true});
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(
        child: SizedBox(
          width: 26,
          height: 30,
          child: Stack(
            children: [
              if (filled)
                const Positioned(left: 4, child: BlackjackCard(width: 18)),
              if (filled)
                const Positioned(top: 3, child: BlackjackCard(width: 18))
              else
                Container(
                  width: 18,
                  height: 24,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppTheme.cardBrass),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(
            color: AppTheme.cardIvory,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class TableCounter extends StatelessWidget {
  const TableCounter({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
  });
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
    decoration: BoxDecoration(
      color: AppTheme.tableShadow,
      border: Border.all(color: color.withValues(alpha: .45)),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}
