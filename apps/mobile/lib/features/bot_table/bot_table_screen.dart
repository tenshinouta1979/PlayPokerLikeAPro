import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:poker_engine/poker_engine.dart' as engine;

import '../../data/poker_beginner_progress.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../blackjack/blackjack_feedback.dart';
import '../blackjack/blackjack_table_art.dart';
import '../navigation/game_exit_dialog.dart';
import 'bot_table_beginner.dart';
import 'bot_table_controller.dart';
import 'bot_table_text.dart';
import 'poker_pulse_dialog.dart';

BotTableController _liveTable() =>
    BotTableController(botDelay: const Duration(milliseconds: 230));

class BotTableScreen extends StatefulWidget {
  const BotTableScreen({
    super.key,
    this.createController = _liveTable,
    this.feedback,
    this.initialFeel = defaultBlackjackFeel,
    this.saveFeel,
    this.trainingBuilder,
    this.pulseSeed,
    this.beginnerProgress,
  });

  final BotTableController Function() createController;
  final BlackjackFeedback? feedback;
  final BlackjackFeel initialFeel;
  final Future<void> Function(BlackjackFeel)? saveFeel;
  final WidgetBuilder? trainingBuilder;
  final int? pulseSeed;
  final PokerBeginnerProgress? beginnerProgress;

  @override
  State<BotTableScreen> createState() => _BotTableScreenState();
}

enum _Setting { sound, haptics, hud }

class _BotTableScreenState extends State<BotTableScreen> {
  late final _controller = widget.createController()..addListener(_onTurn);
  late var _feel = widget.initialFeel;
  final _focus = FocusNode();
  late final _pulses = engine.PokerPulseSession(seed: widget.pulseSeed);
  bool _pulseOpen = false;
  bool _fastPulse = false;
  bool _showHud = false;
  bool _sizing = false;
  bool _confirmingExit = false;
  bool _chartOpen = false;
  late final _beginner = widget.beginnerProgress ?? PokerBeginnerProgress();
  final _decisions = <StreetDecision>[];
  (int, int)? _strengthSpot;
  engine.BeginnerStrength? _strength;
  late engine.BotTableView _last;

  @override
  void initState() {
    super.initState();
    _last = _controller.view;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    widget.feedback?.silence();
    super.dispose();
  }

  void _sound(BlackjackCue cue) {
    if (_feel.sound) widget.feedback?.play(cue);
  }

  void _buzz(BlackjackBuzz buzz) {
    if (_feel.haptics) widget.feedback?.vibrate(buzz);
  }

  void _onTurn() {
    final view = _controller.view;
    if (view.number != _last.number) {
      _decisions.clear();
      _sound(BlackjackCue.deal);
      _buzz(BlackjackBuzz.light);
    } else {
      if (view.board.length > _last.board.length) _sound(BlackjackCue.flip);
      if (view.actions.length > _last.actions.length &&
          view.actions.last.chipsAdded > 0) {
        _sound(BlackjackCue.bet);
      }
      if (view.complete && !_last.complete) {
        _sound(BlackjackCue.payout);
        if (_paid(view).containsKey(engine.BotTableSession.hero)) {
          _sound(BlackjackCue.win);
          _buzz(BlackjackBuzz.medium);
        } else if (!_controller.session.canDeal) {
          _sound(BlackjackCue.bust);
          _buzz(BlackjackBuzz.heavy);
        }
      }
    }
    _last = view;
  }

  void _maybePulse() {
    if (_pulseOpen || _confirmingExit || !_controller.ready) {
      return;
    }
    final pulse = _pulses.atDecision(_controller.view);
    if (pulse == null) return;
    _pulseOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showPulse(pulse);
    });
  }

  Future<void> _showPulse(engine.PokerPulse pulse) async {
    _sound(BlackjackCue.pulseOpen);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: pulse.kind == engine.PokerPulseKind.decision
          ? AppTheme.pulseShade.withValues(alpha: .55)
          : AppTheme.pulseShade,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => PokerPulseDialog(
        pulse: pulse,
        spot: _controller.view,
        onAnswer: (choice, elapsed) {
          widget.feedback?.activate();
          _buzz(BlackjackBuzz.selection);
          final reward = _pulses.answer(choice, elapsed);
          _sound(reward.correct ? BlackjackCue.correct : BlackjackCue.wrong);
          if (reward.correct) {
            _controller.session.awardHeroBonus(reward.chips);
            _buzz(BlackjackBuzz.medium);
            if (reward.streak > 1) _sound(BlackjackCue.streakUp);
          }
          setState(() => _fastPulse = reward.fast);
          return reward;
        },
      ),
    );
    if (!mounted) return;
    final followUp = _pulses.pending;
    if (followUp != null && followUp != pulse) {
      await _showPulse(followUp);
      return;
    }
    setState(() => _pulseOpen = false);
    _focus.requestFocus();
  }

  Future<void> _setting(_Setting setting) async {
    widget.feedback?.activate();
    if (setting == _Setting.hud) {
      setState(() => _showHud = !_showHud);
      _focus.requestFocus();
      return;
    }
    final next = setting == _Setting.sound
        ? (sound: !_feel.sound, haptics: _feel.haptics)
        : (sound: _feel.sound, haptics: !_feel.haptics);
    if (!next.sound) widget.feedback?.silence();
    setState(() => _feel = next);
    _focus.requestFocus();
    try {
      await widget.saveFeel?.call(next);
    } catch (_) {
      // The setting still applies to the current table.
    }
  }

  void _play(engine.PlayerAction action) {
    if (_pulseOpen || !_controller.ready) return;
    widget.feedback?.activate();
    if (action.type == engine.ActionType.fold) _sound(BlackjackCue.discard);
    _focus.requestFocus();
    if (_sizing) setState(() => _sizing = false);
    final view = _controller.view;
    final decision = engine.PokerBeginner.grade(
      view,
      action,
      _controller.heroAnalysis!,
    );
    _decisions.add((street: view.street, decision: decision));
    unawaited(_beginner.record(decision.grade).catchError((Object _) {}));
    _controller.act(action);
  }

  Future<void> _showChart() async {
    if (_pulseOpen ||
        _chartOpen ||
        !mounted ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final view = _controller.view;
    final position = view.seats.first.position ?? engine.TablePosition.button;
    _chartOpen = true;
    await showDialog<void>(
      context: context,
      builder: (_) => BeginnerChartDialog(position: position),
    );
    if (!mounted) return;
    _chartOpen = false;
    _focus.requestFocus();
  }

  engine.BeginnerStrength? _currentStrength(engine.BotTableView view) {
    final spot = (view.number, view.board.length);
    if (_strengthSpot != spot) {
      _strengthSpot = spot;
      final hole = view.seats.first.hand?.holeCards;
      _strength = hole == null || hole.length != 2
          ? null
          : engine.PokerBeginner.strength(hole, view.board);
    }
    return _strength;
  }

  void _checkCall() {
    if (_pulseOpen || !_controller.ready) return;
    final legal = _controller.view.legal!;
    _play(
      legal.canCheck
          ? const engine.PlayerAction.check()
          : const engine.PlayerAction.call(),
    );
  }

  void _raise() {
    if (_pulseOpen ||
        !_controller.ready ||
        _controller.view.legal?.aggression == null) {
      return;
    }
    widget.feedback?.activate();
    _focus.requestFocus();
    setState(() => _sizing = !_sizing);
  }

  void _preset(int index) {
    if (!_sizing || !_controller.ready) return;
    final view = _controller.view;
    final legal = view.legal!;
    final target = _target(view, index);
    _play(
      legal.aggression == engine.ActionType.bet
          ? engine.PlayerAction.bet(target)
          : engine.PlayerAction.raiseTo(target),
    );
  }

  int _target(engine.BotTableView view, int index) => index == 3
      ? view.legal!.maxTo!
      : view.targetForPotFraction([.33, .75, 1.0][index]);

  void _next({bool rebuy = false}) {
    if (_pulseOpen || !_controller.view.complete) return;
    final session = _controller.session;
    if (!session.canDeal && !session.canRebuy) return;
    widget.feedback?.activate();
    _focus.requestFocus();
    _controller.next(rebuy: rebuy || !session.canDeal);
  }

  Future<void> _escape({required bool root}) async {
    if (_pulseOpen ||
        _confirmingExit ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (_sizing) {
      setState(() => _sizing = false);
      return;
    }
    if (!root) return;
    if (!_controller.view.complete) {
      final t = AppLocalizations.of(context);
      _confirmingExit = true;
      final confirmed = await confirmGameExit(
        context,
        question: t.gameLeaveHand,
        exitLabel: t.gameExitToTitle,
      );
      if (!mounted) return;
      setState(() => _confirmingExit = false);
      if (!confirmed) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final root = widget.trainingBuilder != null;
    final table = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyG, includeRepeats: false):
            _showChart,
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          includeRepeats: false,
        ): () =>
            _play(const engine.PlayerAction.fold()),
        const SingleActivator(LogicalKeyboardKey.keyC, includeRepeats: false):
            _checkCall,
        const SingleActivator(LogicalKeyboardKey.keyR, includeRepeats: false):
            _raise,
        const SingleActivator(
          LogicalKeyboardKey.escape,
          includeRepeats: false,
        ): () =>
            _escape(root: root),
        const SingleActivator(
          LogicalKeyboardKey.digit1,
          includeRepeats: false,
        ): () =>
            _preset(0),
        const SingleActivator(
          LogicalKeyboardKey.digit2,
          includeRepeats: false,
        ): () =>
            _preset(1),
        const SingleActivator(
          LogicalKeyboardKey.digit3,
          includeRepeats: false,
        ): () =>
            _preset(2),
        const SingleActivator(
          LogicalKeyboardKey.digit4,
          includeRepeats: false,
        ): () =>
            _preset(3),
        const SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
            _next,
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: AppTheme.tableShadow,
            toolbarHeight: 44,
            automaticallyImplyLeading: !root,
            title: Text(
              t.pokerHoldem,
              style: AppTheme.display.copyWith(fontSize: 23),
            ),
            actions: [
              if (widget.trainingBuilder case final training?)
                TextButton(
                  onPressed: () async {
                    if (_pulseOpen) return;
                    await Navigator.of(
                      context,
                    ).push<void>(MaterialPageRoute(builder: training));
                    if (mounted) _focus.requestFocus();
                  },
                  child: Text(t.pokerTraining),
                ),
              if (root)
                TextButton(
                  onPressed: () {
                    if (!_pulseOpen) Navigator.pop(context);
                  },
                  child: Text(t.gameExitToTitle),
                ),
            ],
          ),
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: AppTheme.tableBackdrop),
            child: SafeArea(
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) {
                  if (ModalRoute.isCurrentOf(context) != false) _maybePulse();
                  final view = _controller.view;
                  final toCall = view.heroTurn ? view.legal!.toCall : null;
                  final heroActionLabel = switch (toCall) {
                    null => null,
                    0 => t.botCheck,
                    final int amount => t.botCall(chips(t, amount)),
                  };
                  final strength = _currentStrength(view);
                  final content = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: BannerPlate(
                          fill: AppTheme.tableWood,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceAround,
                                children: [
                                  Text(
                                    t.botHand(view.number),
                                    style: AppTheme.display,
                                  ),
                                  Text(
                                    t.botBlinds(
                                      engine.BotTableSession.smallBlind,
                                      engine.BotTableSession.bigBlind,
                                    ),
                                  ),
                                  PopupMenuButton<_Setting>(
                                    enabled: !_pulseOpen,
                                    tooltip: t.pokerTableSettings,
                                    icon: Icon(
                                      _feel.sound
                                          ? Icons.volume_up
                                          : Icons.volume_off,
                                      size: 19,
                                    ),
                                    onSelected: _setting,
                                    itemBuilder: (_) => [
                                      CheckedPopupMenuItem(
                                        value: _Setting.sound,
                                        checked: _feel.sound,
                                        child: Text(
                                          _feel.sound
                                              ? t.bjSoundOn
                                              : t.bjSoundOff,
                                        ),
                                      ),
                                      CheckedPopupMenuItem(
                                        value: _Setting.haptics,
                                        checked: _feel.haptics,
                                        child: Text(
                                          _feel.haptics
                                              ? t.bjHapticsOn
                                              : t.bjHapticsOff,
                                        ),
                                      ),
                                      CheckedPopupMenuItem(
                                        value: _Setting.hud,
                                        checked: _showHud,
                                        child: Text(t.pokerHud),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Wrap(
                                  spacing: 12,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    Text(t.pokerPulseStreak(_pulses.streak)),
                                    Text(
                                      t.pokerPulseChips(
                                        chips(t, _pulses.bonus),
                                      ),
                                    ),
                                    if (_fastPulse)
                                      Text(
                                        t.pokerPulseFast(engine.pokerFastBonus),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                t.pokerBeginnerProgress(
                                  _beginner.percent,
                                  _beginner.count,
                                  engine.PokerBeginner.window,
                                  engine.PokerBeginner.target,
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.cardPaper,
                                ),
                                maxLines: 2,
                              ),
                            ),
                            TextButton(
                              onPressed: _showChart,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Text(t.pokerBeginnerChartKey),
                            ),
                          ],
                        ),
                      ),
                      if (_showHud)
                        _Hud(view: view, analysis: _controller.heroAnalysis),
                      Expanded(
                        child: _Stage(
                          view: view,
                          heroActionLabel: heroActionLabel,
                          decision: _decisions.lastOrNull,
                          summary: view.complete
                              ? beginnerHandSummary(t, _decisions)
                              : null,
                        ),
                      ),
                      Text(
                        strength == null
                            ? ''
                            : beginnerStrengthText(t, strength),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.cardPaper,
                          fontSize: 12,
                        ),
                      ),
                      Padding(
                        key: const ValueKey('poker-action-bar'),
                        padding: const EdgeInsets.fromLTRB(10, 3, 10, 9),
                        child: _actions(t, view, heroActionLabel),
                      ),
                    ],
                  );
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 770),
                      child: content,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    if (!root) return table;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_pulseOpen) Navigator.pop(context);
      },
      child: table,
    );
  }

  Widget _actions(
    AppLocalizations t,
    engine.BotTableView view,
    String? heroActionLabel,
  ) {
    if (view.complete) {
      final canDeal = _controller.session.canDeal;
      final paid = _paid(view);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(
            paid.entries
                .map((e) => t.botShare(playerName(t, e.key), chips(t, e.value)))
                .join(t.bjOutcomeSeparator),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.display.copyWith(color: AppTheme.gold),
          ),
          Row(
            spacing: 7,
            children: [
              Expanded(
                child: _button(
                  t.pokerKey(
                    canDeal ? t.botNextHand : t.botRebuy,
                    t.pokerEnter,
                  ),
                  _next,
                  primary: true,
                  singleLine: true,
                ),
              ),
              if (canDeal && _controller.session.canRebuy)
                TextButton(
                  onPressed: () => _next(rebuy: true),
                  child: Text(t.botRebuy),
                ),
            ],
          ),
        ],
      );
    }
    if (_controller.failed) return _button(t.botTryAgain, _controller.advance);
    final legal = view.legal;
    final ready = !_pulseOpen && _controller.ready;
    if (_sizing && ready && legal?.aggression != null) {
      final labels = [
        t.botPotShortcut(33),
        t.botPotShortcut(75),
        t.pokerPotSize,
        t.botAllIn,
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            spacing: 5,
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: _button(
                    t.pokerPreset(
                      t.pokerKey(labels[i], '${i + 1}'),
                      chips(t, _target(view, i)),
                    ),
                    () => _preset(i),
                  ),
                ),
            ],
          ),
          TextButton(onPressed: _raise, child: Text(t.botCancelSizing)),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Text(ready ? t.botYourTurn : t.botThinking, style: AppTheme.display),
        Row(
          spacing: 7,
          children: [
            Expanded(
              child: _button(
                t.pokerKey(t.botFold, 'F'),
                ready ? () => _play(const engine.PlayerAction.fold()) : null,
              ),
            ),
            Expanded(
              flex: 2,
              child: _button(
                t.pokerKey(heroActionLabel ?? t.botCheck, 'C'),
                ready ? _checkCall : null,
                primary: true,
                singleLine: true,
              ),
            ),
            Expanded(
              child: _button(
                t.pokerKey(
                  legal?.aggression == engine.ActionType.bet
                      ? t.botBet
                      : t.botRaise,
                  'R',
                ),
                ready && legal?.aggression != null ? _raise : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _button(
    String label,
    VoidCallback? action, {
    bool primary = false,
    bool singleLine = false,
  }) => FilledButton(
    style: forgedButtonStyle(prominent: primary, enabled: action != null),
    onPressed: action,
    child: singleLine
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, softWrap: false),
          )
        : Text(label, textAlign: TextAlign.center),
  );
}

Map<int, int> _paid(engine.BotTableView view) {
  final paid = <int, int>{};
  for (final award in view.awards.where((award) => !award.isRefund)) {
    for (final share in award.shares.entries) {
      paid.update(
        share.key,
        (amount) => amount + share.value,
        ifAbsent: () => share.value,
      );
    }
  }
  return paid;
}

class _Stage extends StatelessWidget {
  const _Stage({
    required this.view,
    required this.heroActionLabel,
    required this.decision,
    required this.summary,
  });
  final String? heroActionLabel;
  final engine.BotTableView view;
  final StreetDecision? decision;
  final String? summary;

  static const seats = [
    Alignment(0, .91),
    Alignment(-.95, .72),
    Alignment(-.92, -.91),
    Alignment(0, -.92),
    Alignment(.92, -.91),
    Alignment(.95, .72),
  ];

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final paid = _paid(view);
    final latest = {for (final play in view.actions) play.seat: play};
    final showdown =
        view.complete &&
        view.seats
            .skip(1)
            .any((seat) => seat.hand?.holeCards.isNotEmpty ?? false);
    final last = view.actions.lastOrNull;
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppTheme.tableStage),
      child: RepaintBoundary(
        child: CustomPaint(
          key: const ValueKey('poker-stage'),
          painter: const StageMural(),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final compact = bounds.maxHeight < 470;
              final cardWidth = math.min(
                math.min(66.0, (bounds.maxWidth - 34) / 5),
                bounds.maxHeight * (compact ? .111 : .132),
              );
              final holeWidth = math.min(
                104.0,
                bounds.maxHeight * (compact ? .12 : .148),
              );
              final heroBottom = compact ? 6.0 : bounds.maxHeight * .045;
              const seatHeight = 70.0;
              const coachHeight = 72.0;
              final coachBottom =
                  heroBottom +
                  seatHeight +
                  holeWidth * 1.34 +
                  (compact ? 10 : 12);
              final boardBottom = coachBottom + coachHeight + 5;
              final potAlignment = Alignment(
                0,
                1 -
                    2 *
                        (boardBottom + cardWidth * 1.34 + 20) /
                        bounds.maxHeight,
              );
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: [
                  for (var seat = 1; seat < seats.length; seat++)
                    Align(
                      alignment: compact && seat >= 2 && seat <= 4
                          ? Alignment(seats[seat].x, -.99)
                          : seats[seat],
                      child: SizedBox(
                        width:
                            bounds.maxWidth *
                            (seat == 1 || seat == 5 ? .25 : .29),
                        child: _Seat(
                          view: view,
                          index: seat,
                          last: latest[seat],
                          won: paid.containsKey(seat),
                          cardWidth: compact ? 22 : 29,
                          inlineShowdown: compact && seat >= 2 && seat <= 4,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: boardBottom,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 7,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 8,
                          children: [
                            Text(
                              showdown
                                  ? t.botShowdown
                                  : streetName(t, view.street),
                              style: AppTheme.display.copyWith(
                                color: AppTheme.cardIvory,
                              ),
                            ),
                            TableCounter(
                              icon: Icons.toll,
                              label: t.botPot(
                                chips(
                                  t,
                                  view.complete
                                      ? paid.values.fold(
                                          0,
                                          (sum, amount) => sum + amount,
                                        )
                                      : view.pot,
                                ),
                              ),
                              color: AppTheme.cardIvory,
                            ),
                          ],
                        ),
                        Row(
                          key: const ValueKey('poker-board'),
                          mainAxisSize: MainAxisSize.min,
                          spacing: 4,
                          children: [
                            for (var i = 0; i < 5; i++)
                              if (i < view.board.length)
                                TableCardMotion(
                                  key: ValueKey((view.number, i)),
                                  card: view.board[i],
                                  width: cardWidth,
                                  angle: 0,
                                  lift: 0,
                                  interactive: false,
                                  origin: const Offset(-134, -70),
                                  faceDownOnArrival: true,
                                  arrivalDelay: Duration(
                                    milliseconds: i < 3 ? i * 55 : 0,
                                  ),
                                )
                              else
                                ExcludeSemantics(
                                  child: Container(
                                    width: cardWidth,
                                    height: cardWidth * 1.34,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(7),
                                      border: Border.all(
                                        color: AppTheme.cardBrass.withValues(
                                          alpha: .39,
                                        ),
                                      ),
                                      color: AppTheme.tableShadow.withValues(
                                        alpha: .35,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.diamond_outlined,
                                      size: 17,
                                      color: AppTheme.cardBrass,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: heroBottom,
                    left: 0,
                    right: 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        if (view.seats.first.hand?.holeCards case final cards?
                            when cards.isNotEmpty)
                          SizedBox(
                            key: const ValueKey('poker-hero-cards'),
                            width: holeWidth * 1.79,
                            height: holeWidth * 1.34,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                for (final (i, card) in cards.indexed)
                                  Positioned(
                                    left: i * holeWidth * .79,
                                    child: TableCardMotion(
                                      key: ValueKey((view.number, i)),
                                      card: card,
                                      width: holeWidth,
                                      angle: i == 0 ? -.037 : .037,
                                      lift: 0,
                                      interactive: true,
                                      origin: const Offset(-98, -105),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        SizedBox(
                          width: bounds.maxWidth * .43,
                          height: seatHeight,
                          child: _Seat(
                            view: view,
                            index: 0,
                            last: latest[0],
                            won: paid.containsKey(0),
                            currentAction: heroActionLabel,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!reduce &&
                      !view.complete &&
                      last != null &&
                      last.chipsAdded > 0)
                    _ChipFlight(
                      key: ValueKey((view.number, view.actions.length)),
                      from: seats[last.seat],
                      to: potAlignment,
                    ),
                  if (!reduce && view.complete)
                    for (final winner in paid.keys)
                      _ChipFlight(
                        key: ValueKey((view.number, winner, 'award')),
                        from: potAlignment,
                        to: seats[winner],
                      ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: coachBottom,
                    height: coachHeight,
                    child: BeginnerFeedback(
                      key: const ValueKey('poker-coach'),
                      decision: decision,
                      summary: summary,
                      street: view.street,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Seat extends StatelessWidget {
  const _Seat({
    required this.view,
    required this.index,
    required this.last,
    required this.won,
    this.currentAction,
    this.cardWidth = 29,
    this.inlineShowdown = false,
  });
  final engine.BotTableView view;
  final int index;
  final engine.TableAction? last;
  final bool won;
  final String? currentAction;
  final double cardWidth;
  final bool inlineShowdown;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final seat = view.seats[index];
    final active = view.actor == index;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final folded = seat.hand?.folded == true;
    final name = playerName(t, index);
    final cards = seat.hand?.holeCards ?? const <engine.Card>[];
    final action = last;
    final actionLabel =
        currentAction ?? (action == null ? null : playName(t, action));
    final actionChip = actionLabel == null
        ? const SizedBox(height: 17)
        : DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.tableShadow,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                actionLabel,
                style: Theme.of(context).textTheme.labelSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          );
    final revealedCards = index != 0 && cards.isNotEmpty
        ? Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              for (final (i, card) in cards.indexed)
                TableCardMotion(
                  key: ValueKey((view.number, i)),
                  card: card,
                  width: cardWidth,
                  angle: 0,
                  lift: 0,
                  interactive: false,
                  origin: const Offset(0, 12),
                  faceDownOnArrival: true,
                ),
            ],
          )
        : null;
    const sigils = [
      Icons.diamond,
      Icons.shield,
      Icons.balance,
      Icons.bolt,
      Icons.anchor,
      Icons.local_fire_department,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 3,
      children: [
        if (inlineShowdown && revealedCards != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 3,
            children: [
              Flexible(child: actionChip),
              revealedCards,
            ],
          )
        else ...[
          actionChip,
          ?revealedCards,
        ],
        AnimatedContainer(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 190),
          decoration: BoxDecoration(
            boxShadow: won
                ? const [
                    BoxShadow(
                      color: AppTheme.cardBrass,
                      blurRadius: 13,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: BannerPlate(
            fill: active || won ? AppTheme.ember : AppTheme.tableWood,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: Row(
                spacing: 4,
                children: [
                  Icon(
                    sigils[index],
                    color: folded ? AppTheme.steel : AppTheme.cardBrass,
                    size: 16,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          index == 0
                              ? '$name · ${positionName(t, seat.position)}'
                              : name,
                          style: AppTheme.display.copyWith(fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Row(
                          spacing: 4,
                          children: [
                            const _ChipStack(),
                            Flexible(
                              child: Text(
                                seat.sittingOut
                                    ? t.botSittingOut
                                    : chips(t, seat.stack),
                                style: Theme.of(context).textTheme.labelSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChipStack extends StatelessWidget {
  const _ChipStack();
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 15,
    height: 12,
    child: Stack(
      children: [
        for (final top in [6.0, 3.0, 0.0])
          Positioned(
            top: top,
            left: 0,
            right: 0,
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                color: top == 0 ? AppTheme.cardBrass : AppTheme.ember,
                border: Border.all(color: AppTheme.cardIvory, width: .65),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ChipFlight extends StatelessWidget {
  const _ChipFlight({super.key, required this.from, required this.to});
  final Alignment from, to;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 315),
        curve: Curves.easeOutCubic,
        child: const RepaintBoundary(child: _ChipStack()),
        builder: (_, value, child) => Align(
          alignment: Alignment.lerp(from, to, value)!,
          child: Opacity(opacity: ((1 - value) * 3).clamp(0, 1), child: child),
        ),
      ),
    ),
  );
}

class _Hud extends StatelessWidget {
  const _Hud({required this.view, required this.analysis});
  final engine.BotTableView view;
  final engine.HeroAnalysis? analysis;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final label in [
            '${t.botEquity} ${analysis == null ? t.botNoValue : equity(t, analysis!.equity)}',
            '${t.botPotOdds} ${view.potOdds == null ? t.botNoValue : equity(t, view.potOdds!)}',
            '${t.botOuts} ${analysis?.improvementCards ?? t.botNoValue}',
          ])
            Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
