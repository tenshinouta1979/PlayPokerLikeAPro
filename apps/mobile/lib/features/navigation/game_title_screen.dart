import 'dart:math' as math;

import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../blackjack/blackjack_table_art.dart';
import 'game_exit_dialog.dart';
import 'game_termination.dart';

enum TitleGame { blackjack, poker }

class GameTitleScreen extends StatefulWidget {
  const GameTitleScreen({
    super.key,
    required this.onSelect,
    this.onLanguage,
    this.requestTermination = requestGameTermination,
  });

  final Future<void> Function(BuildContext, TitleGame) onSelect;
  final ValueChanged<String>? onLanguage;
  final Future<bool> Function() requestTermination;

  @override
  State<GameTitleScreen> createState() => _GameTitleScreenState();
}

class _GameTitleScreenState extends State<GameTitleScreen> {
  bool _opening = false;
  bool _keyboardInput = false;
  TitleGame? _active;

  void _highlight(TitleGame? game) {
    if (_active != game) setState(() => _active = game);
  }

  void _hover(TitleGame game) {
    _keyboardInput = false;
    _highlight(game);
  }

  void _leave(TitleGame game) {
    if (!_keyboardInput && _active == game) _highlight(null);
  }

  void _key(TitleGame game) {
    _keyboardInput = true;
    _highlight(game);
  }

  void _focus(TitleGame game, bool focused) {
    if (!_keyboardInput) return;
    if (focused) {
      _highlight(game);
    } else if (_active == game) {
      _highlight(null);
    }
  }

  Future<void> _select(TitleGame game) async {
    if (_opening) return;
    _opening = true;
    try {
      await widget.onSelect(context, game);
    } finally {
      _opening = false;
    }
  }

  Future<void> _exit() async {
    if (_opening || ModalRoute.of(context)?.isCurrent != true) return;
    _opening = true;
    try {
      final t = AppLocalizations.of(context);
      Future<bool>? termination;
      final confirmed = await confirmGameExit(
        context,
        question: t.titleExitQuestion,
        exitLabel: t.titleExit,
        onConfirmed: () => termination ??= widget.requestTermination(),
      );
      final result = termination;
      if (!confirmed || result == null || await result || !mounted) return;
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => const _FarewellScreen()));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false):
            _exit,
        const SingleActivator(
          LogicalKeyboardKey.digit1,
          includeRepeats: false,
        ): () =>
            _select(TitleGame.blackjack),
        const SingleActivator(
          LogicalKeyboardKey.digit2,
          includeRepeats: false,
        ): () =>
            _select(TitleGame.poker),
        const SingleActivator(
          LogicalKeyboardKey.numpad1,
          includeRepeats: false,
        ): () =>
            _select(TitleGame.blackjack),
        const SingleActivator(
          LogicalKeyboardKey.numpad2,
          includeRepeats: false,
        ): () =>
            _select(TitleGame.poker),
      },
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppTheme.tableBackdrop),
          child: SafeArea(
            child: Align(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: LayoutBuilder(
                  builder: (_, viewport) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 28,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: math.max(0, viewport.maxHeight - 56),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ExcludeSemantics(
                            child: TweenAnimationBuilder<double>(
                              duration: reduce
                                  ? Duration.zero
                                  : const Duration(milliseconds: 1050),
                              curve: Curves.easeOutCubic,
                              tween: Tween(begin: reduce ? 1 : 0, end: 1),
                              builder: (_, progress, child) =>
                                  Transform.translate(
                                    offset: Offset(0, (1 - progress) * 12),
                                    child: Opacity(
                                      opacity: .6 + progress * .4,
                                      child: child,
                                    ),
                                  ),
                              child: const _TitleCrest(),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Semantics(
                            header: true,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                t.appTitle,
                                style: AppTheme.display.copyWith(
                                  fontSize: 58,
                                  height: 1,
                                  color: AppTheme.cardIvory,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black87,
                                      offset: Offset(0, 4),
                                      blurRadius: 6,
                                    ),
                                    Shadow(
                                      color: AppTheme.ember,
                                      blurRadius: 20,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            t.titleTagline,
                            textAlign: TextAlign.center,
                            style: AppTheme.display.copyWith(
                              fontSize: 20,
                              color: AppTheme.cardPaper,
                            ),
                          ),
                          const SizedBox(height: 30),
                          Row(
                            children: [
                              const Expanded(
                                child: Divider(color: AppTheme.cardBrass),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  t.titleChooseGame,
                                  style: const TextStyle(
                                    color: AppTheme.cardIvory,
                                    letterSpacing: 1.6,
                                  ),
                                ),
                              ),
                              const Expanded(
                                child: Divider(color: AppTheme.cardBrass),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 12,
                              children: [
                                Expanded(
                                  child: _dealtCard(
                                    0,
                                    reduce,
                                    _GameCard(
                                      autofocus: true,
                                      active: _active == TitleGame.blackjack,
                                      onHover: () =>
                                          _hover(TitleGame.blackjack),
                                      onExit: () => _leave(TitleGame.blackjack),
                                      onKey: () => _key(TitleGame.blackjack),
                                      onFocusChange: (focused) =>
                                          _focus(TitleGame.blackjack, focused),
                                      index: '1',
                                      title: t.bjTitle,
                                      skills: t.titleBlackjackSkills,
                                      hint: t.titleBlackjackHint,
                                      fill: AppTheme.tableLight,
                                      cards: const (
                                        Card(Suit.hearts, Rank.king),
                                        Card(Suit.spades, Rank.ace),
                                      ),
                                      onSelect: () =>
                                          _select(TitleGame.blackjack),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _dealtCard(
                                    1,
                                    reduce,
                                    _GameCard(
                                      active: _active == TitleGame.poker,
                                      onHover: () => _hover(TitleGame.poker),
                                      onExit: () => _leave(TitleGame.poker),
                                      onKey: () => _key(TitleGame.poker),
                                      onFocusChange: (focused) =>
                                          _focus(TitleGame.poker, focused),
                                      index: '2',
                                      title: t.titlePoker,
                                      skills: t.titlePokerSkills,
                                      hint: t.titlePokerHint,
                                      fill: AppTheme.ember,
                                      cards: const (
                                        Card(Suit.spades, Rank.king),
                                        Card(Suit.diamonds, Rank.king),
                                      ),
                                      onSelect: () => _select(TitleGame.poker),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (widget.onLanguage case final change?)
                                TextButton(
                                  onPressed: () => change(
                                    t.localeName == 'ko' ? 'en' : 'ko',
                                  ),
                                  child: Semantics(
                                    label: t.titleLanguage,
                                    excludeSemantics: true,
                                    child: Text(
                                      t.localeName == 'ko' ? 'English' : '한국어',
                                    ),
                                  ),
                                ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.cardPaper,
                                  side: const BorderSide(
                                    color: AppTheme.cardBrass,
                                  ),
                                  shape: const BeveledRectangleBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(7),
                                    ),
                                  ),
                                ),
                                onPressed: _exit,
                                child: Text(t.titleExit),
                              ),
                            ],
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
      ),
    );
  }

  Widget _dealtCard(int index, bool reduce, Widget child) {
    if (reduce) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      builder: (_, time, child) {
        final delay = .19 + index * .20;
        final motion = Curves.easeOutCubic.transform(
          ((time - delay) / (1 - delay)).clamp(0.0, 1.0),
        );
        return Transform.translate(
          offset: Offset(0, 34 * (1 - motion)),
          child: Transform.rotate(
            angle: (index == 0 ? -.12 : .12) * (1 - motion),
            child: Opacity(opacity: motion, child: child),
          ),
        );
      },
      child: child,
    );
  }
}

class _FarewellScreen extends StatelessWidget {
  const _FarewellScreen();

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.tableBackdrop),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(child: _TitleCrest()),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      t.titleFarewell,
                      textAlign: TextAlign.center,
                      style: AppTheme.display.copyWith(
                        color: AppTheme.cardIvory,
                        fontSize: 40,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    autofocus: true,
                    style: forgedButtonStyle(prominent: true, enabled: true),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(t.titleBack),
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

class _GameCard extends StatelessWidget {
  const _GameCard({
    this.autofocus = false,
    required this.active,
    required this.onHover,
    required this.onExit,
    required this.onKey,
    required this.onFocusChange,
    required this.index,
    required this.title,
    required this.skills,
    required this.hint,
    required this.fill,
    required this.cards,
    required this.onSelect,
  });

  final bool autofocus;
  final bool active;
  final VoidCallback onHover;
  final VoidCallback onExit;
  final VoidCallback onKey;
  final ValueChanged<bool> onFocusChange;
  final String index;
  final String title;
  final String skills;
  final String hint;
  final Color fill;
  final (Card, Card) cards;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final card = FocusableActionDetector(
      autofocus: autofocus,
      onFocusChange: onFocusChange,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
            ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onKey();
            onSelect();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        onTap: onSelect,
        child: GestureDetector(
          excludeFromSemantics: true,
          onTap: onSelect,
          child: AnimatedContainer(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 170),
            curve: Curves.easeOutCubic,
            transformAlignment: Alignment.center,
            transform: active && !reduce
                ? (Matrix4.identity()
                    ..translateByDouble(0, -6, 0, 1)
                    ..scaleByDouble(1.025, 1.025, 1, 1))
                : Matrix4.identity(),
            padding: const EdgeInsets.all(6),
            decoration: ShapeDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.cardIvory,
                  AppTheme.cardBrass,
                  AppTheme.cardInk,
                ],
              ),
              shape: BeveledRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(16)),
                side: BorderSide(
                  color: active ? AppTheme.cardIvory : AppTheme.cardInk,
                  width: 2,
                ),
              ),
              shadows: [
                const BoxShadow(
                  color: Colors.black87,
                  offset: Offset(0, 6),
                  blurRadius: 9,
                ),
                if (active)
                  const BoxShadow(
                    color: AppTheme.ember,
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
              ],
            ),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [fill, AppTheme.tableShadow],
                ),
                shape: const BeveledRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(10)),
                  side: BorderSide(color: AppTheme.cardBrass),
                ),
              ),
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  PositionedDirectional(
                    start: 9,
                    top: 9,
                    child: ExcludeSemantics(
                      child: BannerPlate(
                        fill: AppTheme.tableShadow,
                        child: SizedBox.square(
                          dimension: 25,
                          child: Center(
                            child: Text(
                              index,
                              style: AppTheme.display.copyWith(
                                color: AppTheme.cardIvory,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 26, 8, 17),
                    child: Column(
                      children: [
                        ExcludeSemantics(
                          child: _CardPair(cards: cards, width: 46),
                        ),
                        const SizedBox(height: 12),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            title,
                            style: AppTheme.display.copyWith(
                              fontSize: 31,
                              color: AppTheme.cardIvory,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          skills,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.cardPaper,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          hint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.cardIvory,
                            fontSize: 12,
                            height: 1.25,
                          ),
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
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(),
      onHover: (_) => onHover(),
      onExit: (_) => onExit(),
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent) onKey();
          return KeyEventResult.ignored;
        },
        child: card,
      ),
    );
  }
}

class _CardPair extends StatelessWidget {
  const _CardPair({required this.cards, required this.width});

  final (Card, Card) cards;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: width * 1.52,
    width: width * 1.95,
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final (side, card) in [(-1, cards.$1), (1, cards.$2)])
          Transform.translate(
            offset: Offset(side * width * .29, 0),
            child: Transform.rotate(
              angle: side * .22,
              child: BlackjackCard(card: card, width: width),
            ),
          ),
      ],
    ),
  );
}

class _TitleCrest extends StatelessWidget {
  const _TitleCrest();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 282,
    height: 204,
    child: CustomPaint(
      painter: const _CrestPainter(),
      child: const Align(
        alignment: Alignment(0, -.13),
        child: _CardPair(
          cards: (Card(Suit.hearts, Rank.ace), Card(Suit.spades, Rank.ace)),
          width: 64,
        ),
      ),
    ),
  );
}

class _CrestPainter extends CustomPainter {
  const _CrestPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 282, size.height / 204);
    const center = Offset(141, 96);
    final paint = Paint();
    canvas.drawCircle(
      center,
      107,
      paint
        ..shader = const RadialGradient(
          colors: [AppTheme.ember, Colors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: 107)),
    );
    paint.shader = null;
    final shield = Path()
      ..moveTo(141, 7)
      ..lineTo(218, 32)
      ..lineTo(208, 105)
      ..quadraticBezierTo(200, 152, 141, 184)
      ..quadraticBezierTo(82, 152, 74, 105)
      ..lineTo(64, 32)
      ..close();
    canvas.drawPath(shield, paint..color = AppTheme.tableShadow);
    canvas.drawPath(
      shield,
      paint
        ..color = AppTheme.cardBrass
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(center, 60, paint..strokeWidth = 1);
    for (final side in [-1, 1]) {
      for (var i = 0; i < 3; i++) {
        final y = 79.0 + i * 17;
        final x = 141.0 + side * (108.0 - i * 4);
        canvas.drawLine(
          Offset(x, y),
          Offset(x - side * (18 - i * 2), y),
          paint,
        );
      }
    }
    for (final (offset, fill) in [
      (const Offset(116, 155), AppTheme.tableLight),
      (const Offset(166, 155), AppTheme.ember),
      (const Offset(141, 173), AppTheme.cardInk),
    ]) {
      canvas.drawCircle(
        offset,
        19,
        paint
          ..style = PaintingStyle.fill
          ..color = fill,
      );
      paint
        ..color = AppTheme.cardBrass
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(offset, 19, paint);
      canvas.drawCircle(offset, 12, paint);
      for (var i = 0; i < 6; i++) {
        final angle = i * math.pi / 3;
        final direction = Offset(math.cos(angle), math.sin(angle));
        canvas.drawLine(
          offset + direction * 14,
          offset + direction * 18,
          paint,
        );
      }
      canvas.drawCircle(offset, 4, paint..style = PaintingStyle.fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CrestPainter oldDelegate) => false;
}
