import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'blackjack_pulse_dialog.dart';
import 'blackjack_table_art.dart';

enum _Mode {
  rookie(1),
  casino(4),
  sharp(4),
  bankroll(4);

  const _Mode(this.decks);
  final int decks;
}

class BlackjackScreen extends StatefulWidget {
  const BlackjackScreen({
    super.key,
    this.session,
    this.sharpSession,
    this.highRollerSession,
    this.highRollerBalance,
    this.saveHighRoller,
    this.pulseSeed,
    required this.pokerBuilder,
  });

  final BlackjackSession? session;
  final BlackjackSession? sharpSession;
  final BlackjackSession? highRollerSession;
  final int? highRollerBalance;
  final Future<void> Function(int)? saveHighRoller;
  final int? pulseSeed;
  final WidgetBuilder pokerBuilder;

  @override
  State<BlackjackScreen> createState() => _BlackjackScreenState();
}

class _BlackjackScreenState extends State<BlackjackScreen> {
  static const _chips = [1000, 2500, 5000, 10000];
  late final _tables = {
    _Mode.rookie: _Table(
      widget.session ?? BlackjackSession(),
      widget.pulseSeed,
    ),
    if (widget.sharpSession case final session?)
      _Mode.sharp: _Table(session, widget.pulseSeed),
    if (widget.highRollerSession case final session?)
      _Mode.bankroll: _Table(session, widget.pulseSeed),
  };
  _Mode _mode = _Mode.rookie;
  _Table get _table => _tables[_mode]!;
  BlackjackSession get _game => _table.game;
  int get _bet => _table.bet;
  int? _dealBeat;
  bool _shuffling = false;
  bool _quizOpen = false;
  bool _saveFailed = false;
  List<(Card?, int, int, bool)> _sweep = const [];
  int _handSerial = 0;
  Timer? _timer;
  final _focus = FocusNode();

  bool get _moving =>
      _shuffling ||
      _quizOpen ||
      _dealBeat != null ||
      _game.phase == BlackjackPhase.dealer;
  bool get _canDeal => !_moving && _game.canBet && _bet <= _game.bankroll;
  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);
  bool get _isBankroll => _mode == _Mode.bankroll;
  bool get _runOver =>
      _isBankroll && _game.canBet && _game.bankroll < highRollerUnit;

  HighRollerBetGrade _gradeBet() => gradeHighRollerBet(
    wager: _bet,
    bankroll: _game.bankroll,
    trueCount: highRollerWagerCount(_game),
    correctCountReward: _table.correctCountReward,
  );

  Future<void> _saveBankroll() async {
    if (!_isBankroll) return;
    try {
      await widget.saveHighRoller?.call(_game.bankroll);
      if (mounted && _saveFailed) setState(() => _saveFailed = false);
    } catch (_) {
      if (mounted && !_saveFailed) setState(() => _saveFailed = true);
    }
  }

  void _deal() {
    if (!_canDeal) return;
    _focus.requestFocus();
    if (_isBankroll) _table.wagerGrade = _gradeBet();
    _sweep = _reduceMotion
        ? const []
        : [
            for (final (i, card) in _game.dealerCards.indexed)
              (card, i, _game.dealerCards.length, false),
            for (final hand in _game.playerHands)
              for (final (i, card) in hand.indexed)
                (card, i, hand.length, true),
          ];
    if (_game.willShuffle && !_reduceMotion) {
      setState(() => _shuffling = true);
      _timer = Timer(const Duration(milliseconds: 650), _startHand);
    } else {
      _startHand();
    }
  }

  void _startHand() {
    setState(() {
      _shuffling = false;
      _handSerial++;
      _game.startHand(_bet);
      _table.coach = null;
      if (_isBankroll) {
        _table.trainingBonus = _table.wagerGrade!.bonus;
        _table.correctCountReward = 0;
      }
      _dealBeat = _reduceMotion ? null : 1;
    });
    _saveBankroll();
    if (_dealBeat == null) {
      _initialDecision();
    } else {
      _timer = Timer.periodic(const Duration(milliseconds: 85), (timer) {
        if (_dealBeat == 4) {
          timer.cancel();
          setState(() => _dealBeat = null);
          _initialDecision();
        } else {
          setState(() => _dealBeat = _dealBeat! + 1);
        }
      });
    }
  }

  void _initialDecision() {
    if (_mode == _Mode.sharp && _game.phase == BlackjackPhase.player) {
      final quiz = _table.pulses.firstPlayerDecision(_game);
      if (quiz != null) _showPulse(quiz);
    } else {
      _runDealer();
    }
  }

  void _act(BlackjackAction action) {
    if (_moving || !_game.legalActions.contains(action)) return;
    _focus.requestFocus();
    setState(() {
      if (_mode == _Mode.sharp) {
        final strategy = blackjackSharpPlay(_game)!;
        final correct = action == strategy.recommended;
        final bonus = correct && strategy.deviationThreshold != null ? 200 : 0;
        _table.coach = (strategy: strategy, correct: correct, bonus: bonus);
        _table.trainingBonus += bonus;
      }
      _game.act(action);
    });
    if (_game.phase == BlackjackPhase.settled) {
      _handCompleted();
    } else {
      _saveBankroll();
      _runDealer();
    }
  }

  void _runDealer() {
    if (_game.phase != BlackjackPhase.dealer) return;
    if (_reduceMotion) {
      setState(() {
        while (_game.phase == BlackjackPhase.dealer) {
          _game.advanceDealer();
        }
      });
      _handCompleted();
    } else {
      _timer = Timer.periodic(const Duration(milliseconds: 215), (timer) {
        setState(_game.advanceDealer);
        if (_game.phase != BlackjackPhase.dealer) {
          timer.cancel();
          _handCompleted();
        }
      });
    }
  }

  _Table _newTable(_Mode mode, {int? balance}) => _Table(
    BlackjackSession(
      shoe: BlackjackShoe(deckCount: mode.decks),
      startingBankroll: balance ?? highRollerStartingBankroll,
    ),
    widget.pulseSeed,
  );

  void _reset() {
    setState(() => _tables[_mode] = _newTable(_mode));
    _saveBankroll();
  }

  void _switchTable(_Mode mode) {
    if (_moving || !_game.canBet || mode == _mode) return;
    setState(() {
      _tables.putIfAbsent(
        mode,
        () => _newTable(
          mode,
          balance: mode == _Mode.bankroll ? widget.highRollerBalance : null,
        ),
      );
      _mode = mode;
    });
    _focus.requestFocus();
  }

  void _handCompleted() {
    if (_mode == _Mode.sharp || _isBankroll) {
      if (_table.trainingBonus > 0) {
        setState(() {
          _game.creditTrainingBonus(_table.trainingBonus);
          _table.trainingBonus = 0;
        });
      }
      if (_isBankroll) {
        if (_bet > _game.bankroll) setState(() => _table.bet = highRollerUnit);
        _saveBankroll();
        final quiz = _table.pulses.bankrollHandCompleted(_game);
        if (quiz != null) _showPulse(quiz);
      }
      return;
    }
    final quiz = _table.pulses.handCompleted(_game.shoe);
    if (quiz != null) _showPulse(quiz);
  }

  Future<void> _showPulse(BlackjackPulse quiz) async {
    setState(() => _quizOpen = true);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BlackjackPulseDialog(
        quiz: quiz,
        onAnswer: (choice, elapsed) {
          final reward = _table.pulses.answer(choice, elapsed);
          setState(() {
            if (_game.canBet) {
              _game.creditTrainingBonus(reward.chips);
              if (_isBankroll && quiz.kind == BlackjackPulseKind.trueCount) {
                _table.correctCountReward = reward.chips;
              }
            } else {
              _table.trainingBonus += reward.chips;
            }
          });
          _saveBankroll();
          return reward;
        },
      ),
    );
    if (!mounted) return;
    setState(() => _quizOpen = false);
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  String _money(AppLocalizations text, int cents) =>
      NumberFormat.simpleCurrency(
        locale: text.localeName,
        name: 'USD',
        decimalDigits: cents % 100 == 0 ? 0 : 2,
      ).format(cents / 100);

  String _outcome(AppLocalizations text, BlackjackOutcome outcome) =>
      switch (outcome) {
        BlackjackOutcome.blackjack => text.bjNatural,
        BlackjackOutcome.win => text.bjWin,
        BlackjackOutcome.push => text.bjPush,
        BlackjackOutcome.loss => text.bjLoss,
        BlackjackOutcome.bust => text.bjBust,
        BlackjackOutcome.voided => text.bjVoided,
      };

  String _modeName(AppLocalizations text, _Mode mode) => switch (mode) {
    _Mode.rookie => text.bjRookie,
    _Mode.casino => text.bjCasino,
    _Mode.sharp => text.bjSharp,
    _Mode.bankroll => text.bjHighRoller,
  };

  String _coachText(AppLocalizations text, _Coach coach) {
    final action = switch (coach.strategy.recommended) {
      BlackjackAction.hit => text.bjCoachHit,
      BlackjackAction.stand => text.bjCoachStand,
      BlackjackAction.doubleDown => text.bjCoachDouble,
      BlackjackAction.split => text.bjCoachSplit,
    };
    final threshold = coach.strategy.deviationThreshold;
    if (threshold == null) {
      return coach.correct
          ? text.bjBasicCorrect(action)
          : text.bjBasicMiss(action);
    }
    final count = threshold > 0 ? '+$threshold' : '$threshold';
    return coach.correct
        ? text.bjSharpCorrect(action, count, _money(text, coach.bonus))
        : text.bjSharpMiss(action, count);
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dealer = _game.dealerCards;
    final hands = _game.playerHands;
    final beat = _dealBeat;
    final legal = _moving ? const <BlackjackAction>{} : _game.legalActions;
    final betting = !_moving && _game.canBet;
    final settled = _game.phase == BlackjackPhase.settled;
    final dealerCards = _shuffling
        ? const <Card?>[]
        : beat == null
        ? dealer
        : dealer.take(beat ~/ 2).toList();
    final outcomes = _game.results.map((item) => _outcome(text, item.outcome));
    final net = _game.net;
    final pulses = _table.pulses;
    final reward = pulses.lastReward;
    final coach = _table.coach;
    final chips = _isBankroll
        ? [for (final units in highRollerBetUnits) units * highRollerUnit]
        : _chips;
    final grade = _isBankroll && !_runOver
        ? (betting ? _gradeBet() : _table.wagerGrade)
        : null;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(
          LogicalKeyboardKey.keyH,
          includeRepeats: false,
        ): () =>
            _act(BlackjackAction.hit),
        const SingleActivator(
          LogicalKeyboardKey.keyS,
          includeRepeats: false,
        ): () =>
            _act(BlackjackAction.stand),
        const SingleActivator(
          LogicalKeyboardKey.keyD,
          includeRepeats: false,
        ): () =>
            _act(BlackjackAction.doubleDown),
        const SingleActivator(
          LogicalKeyboardKey.keyP,
          includeRepeats: false,
        ): () =>
            _act(BlackjackAction.split),
        const SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
            _deal,
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: AppTheme.tableShadow,
            title: Text(text.bjTitle),
            actions: [
              TextButton(
                onPressed: _moving
                    ? null
                    : () => Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: widget.pokerBuilder),
                      ),
                child: Text(text.bjPoker),
              ),
            ],
          ),
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: AppTheme.tableBackdrop),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            PopupMenuButton<_Mode>(
                              tooltip: text.bjTables,
                              enabled: betting,
                              onSelected: _switchTable,
                              itemBuilder: (_) => [
                                for (final mode in _Mode.values)
                                  PopupMenuItem(
                                    value: mode,
                                    child: Text(_modeName(text, mode)),
                                  ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        _modeName(text, _mode),
                                        style: theme.textTheme.titleSmall,
                                      ),
                                    ),
                                    const Icon(Icons.arrow_drop_down),
                                  ],
                                ),
                              ),
                            ),
                            TweenAnimationBuilder<int>(
                              key: ValueKey(_table),
                              tween: IntTween(end: _game.bankroll),
                              duration: _reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 250),
                              builder: (_, balance, _) => TableCounter(
                                icon: Icons.monetization_on,
                                label: text.bjBankroll(_money(text, balance)),
                                color: AppTheme.cardIvory,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 12,
                          children: [
                            TableCounter(
                              icon: Icons.diamond,
                              label: text.bjStreak(
                                pulses.streak,
                                pulses.multiplier,
                              ),
                              color: AppTheme.cardGem,
                            ),
                            if (reward != null)
                              Text(
                                text.bjRewards(
                                  '+${_money(text, reward.speedBonus)}',
                                  '+${_money(text, reward.chips)}',
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _StageReaction(
                          shake:
                              settled &&
                              !_shuffling &&
                              !_reduceMotion &&
                              _game.results.any(
                                (item) => item.outcome == BlackjackOutcome.bust,
                              ),
                          child: AnimatedContainer(
                            duration: _reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 250),
                            decoration: BoxDecoration(
                              gradient: AppTheme.tableStage,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                width: 2,
                                color: settled && net > 0 && !_shuffling
                                    ? AppTheme.gold
                                    : AppTheme.cardBrass,
                              ),
                              boxShadow: [
                                if (settled && net > 0 && !_shuffling)
                                  const BoxShadow(
                                    color: Color(0x55FFD740),
                                    blurRadius: 14,
                                  ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: TablePile(
                                              label: text.bjShoe(
                                                _game.shoe.shoeNumber,
                                              ),
                                            ),
                                          ),
                                          Flexible(
                                            child: TablePile(
                                              label: text.bjDiscard(
                                                _game.shoe.discardedCards,
                                              ),
                                              filled:
                                                  _game.shoe.discardedCards >
                                                      0 &&
                                                  !_shuffling,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (_mode.decks == 4)
                                        _DiscardTray(
                                          count: _game.shoe.discardedCards,
                                        ),
                                      const Divider(),
                                      if (_shuffling)
                                        SizedBox(
                                          height: 205,
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [Text(text.bjShuffling)],
                                          ),
                                        )
                                      else ...[
                                        _CardRow(
                                          key: ValueKey((
                                            _table,
                                            _handSerial,
                                            'dealer',
                                          )),
                                          title: text.bjDealer,
                                          cards: dealerCards,
                                        ),
                                        const SizedBox(height: 14),
                                        if (hands.isEmpty)
                                          _CardRow(
                                            title: text.bjYou,
                                            cards: const [],
                                            fan: true,
                                          ),
                                        for (
                                          var i = 0;
                                          i < hands.length;
                                          i++
                                        ) ...[
                                          if (i > 0) const SizedBox(height: 8),
                                          _CardRow(
                                            key: ValueKey((
                                              _table,
                                              _handSerial,
                                              i,
                                            )),
                                            title: hands.length == 1
                                                ? text.bjYou
                                                : text.bjHand(i + 1),
                                            cards: beat == null
                                                ? hands[i]
                                                : hands[i]
                                                      .take((beat + 1) ~/ 2)
                                                      .toList(),
                                            fan: true,
                                            active:
                                                legal.isNotEmpty &&
                                                _game.activeHand == i,
                                          ),
                                        ],
                                      ],
                                    ],
                                  ),
                                  if (_sweep.isNotEmpty &&
                                      (_shuffling || beat != null))
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: ExcludeSemantics(
                                          child: _PileSweep(
                                            cards: _sweep,
                                            shuffle: _shuffling,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_isBankroll && _saveFailed)
                          Text(text.bjBankrollSaveFailed),
                        if (grade != null && !_quizOpen)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              grade.badBet
                                  ? text.bjBadBet
                                  : !grade.correct
                                  ? text.bjOffRamp
                                  : grade.bonus > 0
                                  ? text.bjBetBonus(_money(text, grade.bonus))
                                  : text.bjGoodBet,
                              style: TextStyle(
                                color: grade.badBet
                                    ? AppTheme.negative
                                    : grade.correct
                                    ? AppTheme.positive
                                    : null,
                              ),
                            ),
                          ),
                        if (coach != null)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              _coachText(text, coach),
                              style: TextStyle(
                                color: coach.correct
                                    ? AppTheme.positive
                                    : AppTheme.negative,
                              ),
                            ),
                          ),
                        if (!_shuffling && settled)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              text.bjSettlement(
                                outcomes.join(text.bjOutcomeSeparator),
                                net > 0
                                    ? '+${_money(text, net)}'
                                    : _money(text, net),
                              ),
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: net > 0
                                    ? AppTheme.positive
                                    : (net < 0 ? AppTheme.negative : null),
                              ),
                            ),
                          ),
                        if (betting && _runOver) ...[
                          Text(text.bjRunOver(_money(text, _game.bankroll))),
                          FilledButton(
                            onPressed: _reset,
                            child: Text(text.bjRestartRun),
                          ),
                        ] else if (betting) ...[
                          const SizedBox(height: 8),
                          Text(text.bjBet),
                          if (_isBankroll) Text(text.bjBetRamp),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final chip in chips)
                                ChoiceChip(
                                  label: Text(_money(text, chip)),
                                  selected: _bet == chip,
                                  onSelected: chip <= _game.bankroll
                                      ? (_) => setState(() => _table.bet = chip)
                                      : null,
                                ),
                            ],
                          ),
                          if (_game.bankroll < _chips.first)
                            FilledButton(
                              onPressed: _reset,
                              child: Text(text.bjReset),
                            )
                          else
                            FilledButton(
                              onPressed: _canDeal ? _deal : null,
                              child: Text(text.bjDeal),
                            ),
                          if (_isBankroll)
                            TextButton(
                              onPressed: _reset,
                              child: Text(text.bjResetRun),
                            ),
                        ] else ...[
                          const SizedBox(height: 8),
                          LayoutBuilder(
                            builder: (_, box) => Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final (action, label) in [
                                  (BlackjackAction.hit, text.bjHit),
                                  (BlackjackAction.stand, text.bjStand),
                                  (BlackjackAction.doubleDown, text.bjDouble),
                                  (BlackjackAction.split, text.bjSplit),
                                ])
                                  SizedBox(
                                    width: math.max(0, (box.maxWidth - 8) / 2),
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppTheme.cardIvory,
                                        backgroundColor: AppTheme.tableWood,
                                        disabledBackgroundColor:
                                            AppTheme.tableShadow,
                                        side: BorderSide(
                                          color: legal.contains(action)
                                              ? AppTheme.cardBrass
                                              : AppTheme.tableFelt,
                                          width: 2,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            9,
                                          ),
                                        ),
                                        minimumSize: const Size(0, 46),
                                        textStyle: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      onPressed: legal.contains(action)
                                          ? () => _act(action)
                                          : null,
                                      child: Text(label),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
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

class _Table {
  _Table(this.game, int? pulseSeed)
    : pulses = BlackjackPulseSession(seed: pulseSeed);

  final BlackjackSession game;
  final BlackjackPulseSession pulses;
  int bet = _BlackjackScreenState._chips.first;
  int trainingBonus = 0;
  int correctCountReward = 0;
  HighRollerBetGrade? wagerGrade;
  _Coach? coach;
}

typedef _Coach = ({BlackjackStrategy strategy, bool correct, int bonus});

class _DiscardTray extends StatelessWidget {
  const _DiscardTray({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return Semantics(
      label: text.bjTray,
      excludeSemantics: true,
      child: Row(
        children: [
          Text(text.bjTray),
          const SizedBox(width: 8),
          for (var deck = 0; deck < 4; deck++) ...[
            Expanded(
              child: LinearProgressIndicator(
                value: ((count - 52 * deck) / 52).clamp(0.0, 1.0),
                color: AppTheme.gold,
                backgroundColor: AppTheme.background,
                minHeight: 8,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            if (deck < 3) const SizedBox(width: 3),
          ],
        ],
      ),
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({
    super.key,
    required this.title,
    required this.cards,
    this.fan = false,
    this.active = false,
  });

  final String title;
  final List<Card?> cards;
  final bool fan;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final shown = cards.whereType<Card>().toList();
    final text = AppLocalizations.of(context);
    final value = blackjackValue(shown);
    return Column(
      children: [
        Text(
          shown.isEmpty ? title : text.bjTotal(title, value.total),
          style: TextStyle(color: active ? AppTheme.gold : null),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: fan ? 91 : 77,
          child: LayoutBuilder(
            builder: (_, bounds) => Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (i, card) in cards.indexed)
                  AnimatedPositioned(
                    key: ValueKey(i),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 145),
                    curve: Curves.easeOutCubic,
                    left: _slot(bounds.maxWidth, i, cards.length, fan),
                    top: fan ? 7 : 2,
                    child: TableCardMotion(
                      card: card,
                      angle: fan ? _spread(i, cards.length) * .025 : 0,
                      lift: fan ? _spread(i, cards.length).abs() * .17 : 0,
                      origin: Offset(
                        -17 - _slot(bounds.maxWidth, i, cards.length, fan),
                        fan ? -171 : -70,
                      ),
                      interactive: fan && active,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

double _spread(int i, int count) => count < 2 ? 0 : 2 * i / (count - 1) - 1;

double _slot(double width, int i, int count, bool fan) {
  final step = math.min(
    fan ? 43.0 : 59.0,
    (width - 60) / math.max(1, count - 1),
  );
  return (width - 54) / 2 + (i - (count - 1) / 2) * step;
}

class _StageReaction extends StatefulWidget {
  const _StageReaction({required this.shake, required this.child});
  final bool shake;
  final Widget child;

  @override
  State<_StageReaction> createState() => _StageReactionState();
}

class _StageReactionState extends State<_StageReaction>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 230),
    value: 1,
  );

  @override
  void didUpdateWidget(_StageReaction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shake && !oldWidget.shake) {
      _motion.forward(from: 0);
    } else if (!widget.shake) {
      _motion.value = 1;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    child: widget.child,
    builder: (_, child) {
      final t = _motion.value;
      return Transform.translate(
        offset: Offset(math.sin(t * math.pi * 6) * (1 - t) * 6, 0),
        child: child,
      );
    },
  );
}

class _PileSweep extends StatelessWidget {
  const _PileSweep({required this.cards, required this.shuffle});
  final List<(Card?, int, int, bool)> cards;
  final bool shuffle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, bounds) => Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (card, index, count, fan) in cards)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: shuffle ? 640 : 235),
            child: BlackjackCard(card: card),
            builder: (_, t, child) {
              final discard = Offset(bounds.maxWidth - 106, -16);
              final start = Offset(
                _slot(bounds.maxWidth, index, count, fan),
                fan ? 163 : 73,
              );
              final fromDiscard = shuffle && t > .4;
              final phase = shuffle
                  ? (fromDiscard ? (t - .4) / .6 : t / .4)
                  : t;
              final progress = Curves.easeInOutCubic.transform(phase);
              final offset = Offset.lerp(
                fromDiscard ? discard : start,
                fromDiscard ? const Offset(-18, -16) : discard,
                progress,
              )!;
              return Positioned(
                left: offset.dx,
                top: offset.dy - math.sin(progress * math.pi) * 16,
                child: Transform.scale(
                  scale: fromDiscard ? .35 : 1 - progress * .65,
                  child: Transform.rotate(
                    angle: progress * (fromDiscard ? -.6 : .35),
                    child: fromDiscard ? const BlackjackCard() : child,
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}
