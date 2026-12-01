import 'dart:math' as math;

import 'package:flutter/material.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../shared/card_text.dart';

class BlackjackCard extends StatelessWidget {
  const BlackjackCard({super.key, this.card, this.width = 108});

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
            border: Border.all(
              color: AppTheme.tableShadow,
              width: width * .037,
            ),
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
              border: Border.all(
                color: AppTheme.cardBrass,
                width: width * .025,
              ),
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
                    left: width * .07,
                    child: Text(
                      card!.rank == Rank.ten ? '10' : card!.rank.symbol,
                      style: AppTheme.display.copyWith(
                        color: ink,
                        fontSize: width * .30,
                        height: 1,
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(0, width * .02),
                  child: Text(
                    suit,
                    style: TextStyle(
                      color: ink,
                      fontSize: width * .60,
                      height: 1,
                    ),
                  ),
                ),
                if (card != null && width >= 70)
                  Positioned(
                    bottom: width * .075,
                    left: 0,
                    right: 0,
                    child: BannerPlate(
                      fill: ink,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            suitLabel(text, card!.suit),
                            style: AppTheme.display.copyWith(
                              color: AppTheme.cardIvory,
                              fontSize: width * .13,
                            ),
                          ),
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
    required this.width,
    this.faceDownOnArrival = false,
    this.arrivalDelay = Duration.zero,
  });

  final Card? card;
  final double angle;
  final double lift;
  final Offset origin;
  final bool interactive;
  final double width;
  final bool faceDownOnArrival;
  final Duration arrivalDelay;

  @override
  State<TableCardMotion> createState() => _TableCardMotionState();
}

class _TableCardMotionState extends State<TableCardMotion>
    with SingleTickerProviderStateMixin {
  late final _arrival = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 235) + widget.arrivalDelay,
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
    final card = BlackjackCard(card: widget.card, width: widget.width);
    final back = BlackjackCard(width: widget.width);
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
                      child: t < .5 ? back : child,
                    );
                  }
                  final delay = widget.arrivalDelay.inMilliseconds;
                  final progress =
                      ((_arrival.value * (235 + delay) - delay) / 235).clamp(
                        0.0,
                        1.0,
                      );
                  if (widget.faceDownOnArrival && progress < 1) {
                    final arrive = (progress / .68).clamp(0.0, 1.0);
                    final moving = 1 - Curves.easeOutCubic.transform(arrive);
                    final flip = ((progress - .68) / .32).clamp(0.0, 1.0);
                    return Transform.translate(
                      offset: widget.origin * moving,
                      child: Transform.rotate(
                        angle: -.42 * moving,
                        child: Transform.scale(
                          scaleX: math.max(
                            .025,
                            math.cos(flip * math.pi).abs(),
                          ),
                          child: flip < .5 ? back : child,
                        ),
                      ),
                    );
                  }
                  final remaining = 1 - Curves.easeOutCubic.transform(progress);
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
  const TablePile({
    super.key,
    required this.label,
    required this.count,
    this.filled = true,
  });
  final String label;
  final String count;
  final bool filled;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(
        child: SizedBox(
          width: 72,
          height: 76,
          child: Stack(
            children: [
              if (filled)
                const Positioned(left: 19, child: BlackjackCard(width: 43)),
              if (filled)
                const Positioned(
                  left: 12,
                  top: 7,
                  child: BlackjackCard(width: 43),
                )
              else
                Positioned(
                  left: 12,
                  top: 7,
                  child: Container(
                    width: 43,
                    height: 57,
                    decoration: BoxDecoration(
                      color: AppTheme.tableShadow,
                      border: Border.all(color: AppTheme.cardBrass),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              Positioned(
                right: 0,
                bottom: 3,
                child: BannerPlate(
                  fill: AppTheme.cardInk,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 2,
                    ),
                    child: Text(
                      count,
                      style: AppTheme.display.copyWith(
                        color: AppTheme.cardIvory,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      Text(
        label,
        style: AppTheme.display.copyWith(
          color: AppTheme.cardIvory,
          fontSize: 12,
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
          child: Text(label, style: AppTheme.display.copyWith(color: color)),
        ),
      ],
    ),
  );
}

class BannerPlate extends StatelessWidget {
  const BannerPlate({super.key, required this.fill, required this.child});

  final Color fill;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: fill,
      shape: const BeveledRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(9)),
        side: BorderSide(color: AppTheme.cardBrass),
      ),
      shadows: const [BoxShadow(color: Colors.black54, offset: Offset(0, 3))],
    ),
    child: child,
  );
}

ButtonStyle forgedButtonStyle({
  required bool prominent,
  required bool enabled,
}) => ButtonStyle(
  backgroundColor: WidgetStatePropertyAll(
    enabled
        ? (prominent ? AppTheme.ember : AppTheme.tableWood)
        : AppTheme.tableShadow,
  ),
  foregroundColor: WidgetStatePropertyAll(
    enabled ? AppTheme.cardIvory : AppTheme.steel,
  ),
  side: WidgetStatePropertyAll(
    BorderSide(
      color: enabled ? AppTheme.cardBrass : AppTheme.tableFelt,
      width: prominent ? 3 : 2,
    ),
  ),
  shape: WidgetStatePropertyAll(
    BeveledRectangleBorder(
      borderRadius: BorderRadius.circular(prominent ? 16 : 10),
    ),
  ),
  minimumSize: WidgetStatePropertyAll(Size(0, prominent ? 50 : 44)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
  elevation: WidgetStatePropertyAll(enabled ? (prominent ? 7 : 3) : 0),
  shadowColor: const WidgetStatePropertyAll(Colors.black),
  textStyle: WidgetStatePropertyAll(
    AppTheme.display.copyWith(inherit: false, fontSize: prominent ? 22 : 15),
  ),
);

class StageMural extends CustomPainter {
  const StageMural();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .36);
    final radius = size.width * .39;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = AppTheme.cardBrass.withValues(alpha: .19);
    for (final scale in [.70, .80, 1.0]) {
      canvas.drawCircle(center, radius * scale, pen);
    }
    for (var i = 0; i < 24; i++) {
      final angle = i * math.pi / 12;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * radius * .91,
        center + direction * radius,
        pen,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(center.dx, center.dy - radius * .64)
        ..lineTo(center.dx + radius * .24, center.dy)
        ..lineTo(center.dx, center.dy + radius * .64)
        ..lineTo(center.dx - radius * .24, center.dy)
        ..close(),
      pen..strokeWidth = 2,
    );
    final ink = Paint()..color = AppTheme.tableShadow.withValues(alpha: .62);
    for (final right in [false, true]) {
      double x(double fraction) =>
          size.width * (right ? 1 - fraction : fraction);
      canvas.drawPath(
        Path()
          ..moveTo(x(0), size.height * .12)
          ..lineTo(x(.08), size.height * .22)
          ..lineTo(x(.052), size.height * .29)
          ..lineTo(x(.12), size.height * .53)
          ..lineTo(x(.047), size.height * .63)
          ..lineTo(x(.16), size.height)
          ..lineTo(x(0), size.height)
          ..close(),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(StageMural oldDelegate) => false;
}
