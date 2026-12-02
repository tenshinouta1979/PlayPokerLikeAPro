import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../data/blackjack_stats_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../navigation/game_exit_dialog.dart';
import 'blackjack_feedback.dart';
import 'blackjack_pulse_dialog.dart';
import 'blackjack_run_labels.dart';
import 'blackjack_stats_screen.dart';
import 'blackjack_table_art.dart';

enum _Mode {
  rookie(1),
  casino(4),
  sharp(4),
  bankroll(4);

  const _Mode(this.decks);
  final int decks;
}

enum _FeelOption { sound, haptics }

class BlackjackScreen extends StatefulWidget {
  const BlackjackScreen({
    super.key,
    this.session,
    this.sharpSession,
    this.highRollerSession,
    this.highRollerBalance,
    this.saveHighRoller,
    this.feedback,
    this.initialFeel = defaultBlackjackFeel,
    this.saveFeel,
    this.pulseSeed,
    this.run,
    this.onRunChanged,
    this.runBuilder,
    this.stats,
    this.daily,
    this.scoredDaily = false,
    this.now,
    this.bestRun,
    this.showTitleHome = false,
  });

  final BlackjackSession? session;
  final BlackjackSession? sharpSession;
  final BlackjackSession? highRollerSession;
  final int? highRollerBalance;
  final Future<void> Function(int)? saveHighRoller;
  final BlackjackFeedback? feedback;
  final BlackjackFeel initialFeel;
  final Future<void> Function(BlackjackFeel)? saveFeel;
  final int? pulseSeed;
  final BlackjackRun? run;
  final VoidCallback? onRunChanged;
  final Widget Function(BlackjackFeel)? runBuilder;
  final BlackjackStatsRepository? stats;
  final BlackjackDaily? daily;
  final bool scoredDaily;
  final DateTime Function()? now;
  final int Function()? bestRun;
  final bool showTitleHome;

  @override
  State<BlackjackScreen> createState() => _BlackjackScreenState();
}

class _BlackjackScreenState extends State<BlackjackScreen> {
  static const _chips = [1000, 2500, 5000, 10000];
  late final _tables = {
    if (widget.run == null)
      _Mode.rookie: _Table(
        widget.session ?? BlackjackSession(),
        widget.pulseSeed,
      ),
    if (widget.daily case final daily?) _Mode.casino: _dailyTable(daily),
    if (widget.sharpSession case final session?)
      _Mode.sharp: _Table(session, widget.pulseSeed),
    if (widget.highRollerSession case final session?)
      _Mode.bankroll: _Table(session, widget.pulseSeed),
    if (widget.run case final run?)
      _runMode(run): _Table(
        run.table(),
        run.pulseSeed,
        initialStreak: run.streak,
      ),
  };
  static _Mode _runMode(BlackjackRun run) => switch (run.node!.stop) {
    RunStop.rookie => _Mode.rookie,
    RunStop.sharp || RunStop.elite => _Mode.sharp,
    RunStop.boss => _Mode.bankroll,
    _ => _Mode.casino,
  };
  late _Mode _mode = widget.daily != null
      ? _Mode.casino
      : widget.run == null
      ? _Mode.rookie
      : _runMode(widget.run!);
  BlackjackRun? get _run => widget.run;
  final _runActions = <BlackjackAction>[];
  int _runBonus = 0;
  bool _runRamp = false;
  bool _runFinishing = false;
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
  late var _feel = widget.initialFeel;
  late bool _scoredDaily = widget.scoredDaily;
  bool _dailyFinished = false;
  bool _dailyComplete = false;
  int? _dailyScore;
  bool _leaving = false;
  static int _resultSerial = 0;
  DateTime _now() => (widget.now?.call() ?? DateTime.now()).toUtc();
  BlackjackDaily get _today => BlackjackDaily(_now());
  BlackjackMetrics get _metrics => _run?.metrics ?? _table.metrics;
  bool get _homeTable => _run == null && widget.daily == null;

  bool get _moving =>
      _shuffling ||
      _quizOpen ||
      _leaving ||
      _runFinishing ||
      _dealBeat != null ||
      _game.phase == BlackjackPhase.dealer;
  bool get _canDeal => !_moving && _game.canBet && _bet <= _game.bankroll;
  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);
  bool get _isBankroll => _mode == _Mode.bankroll;
  bool get _practiceBankroll => _isBankroll && _run == null;
  bool get _runOver =>
      _isBankroll && _game.canBet && _game.bankroll < highRollerUnit;

  void _sound(BlackjackCue cue) {
    if (_feel.sound) widget.feedback?.play(cue);
  }

  void _buzz(BlackjackBuzz buzz) {
    if (_feel.haptics) widget.feedback?.vibrate(buzz);
  }

  Future<void> _toggleFeel(_FeelOption option) async {
    widget.feedback?.activate();
    final next = switch (option) {
      _FeelOption.sound => (sound: !_feel.sound, haptics: _feel.haptics),
      _FeelOption.haptics => (sound: _feel.sound, haptics: !_feel.haptics),
    };
    if (_feel.sound && !next.sound) widget.feedback?.silence();
    setState(() => _feel = next);
    try {
      await widget.saveFeel?.call(next);
    } catch (_) {
      // Keep the in-session preference if local storage is unavailable.
    }
  }

  void _selectChip(int chip) {
    if (_bet == chip) return;
    widget.feedback?.activate();
    _sound(BlackjackCue.bet);
    setState(() => _table.bet = chip);
  }

  HighRollerBetGrade _gradeBet() => gradeHighRollerBet(
    wager: _bet,
    bankroll: _game.bankroll,
    trueCount: highRollerWagerCount(_game),
    correctCountReward: _table.correctCountReward,
  );

  Future<void> _saveBankroll() async {
    if (!_practiceBankroll) return;
    try {
      await widget.saveHighRoller?.call(_game.bankroll);
      if (mounted && _saveFailed) setState(() => _saveFailed = false);
    } catch (_) {
      if (mounted && !_saveFailed) setState(() => _saveFailed = true);
    }
  }

  void _deal() {
    if (!_canDeal) return;
    widget.feedback?.activate();
    _focus.requestFocus();
    if (_practiceBankroll) _table.wagerGrade = _gradeBet();
    if (_run case final run?) {
      _runActions.clear();
      _runBonus = 0;
      _runRamp = _bet == run.wagerTarget(_game);
      _table.pulses = BlackjackPulseSession(
        seed: run.pulseSeed ^ run.hands,
        initialStreak: run.streak,
      );
    }
    if (widget.stats != null && _run == null) {
      final target =
          highRollerRamp(highRollerWagerCount(_game)) * highRollerUnit;
      final available = _isBankroll || widget.daily != null
          ? [for (final units in highRollerBetUnits) units * highRollerUnit]
          : _chips;
      _metrics.decision(
        BlackjackSkill.ramp,
        _bet ==
            available.lastWhere(
              (wager) => wager <= target && wager <= _game.bankroll,
              orElse: () => 0,
            ),
      );
    }
    if (_game.dealerCards.isNotEmpty) _sound(BlackjackCue.discard);
    if (_game.willShuffle) _sound(BlackjackCue.reshuffle);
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
    _sound(BlackjackCue.bet);
    _sound(BlackjackCue.deal);
    _buzz(BlackjackBuzz.light);
    setState(() {
      _shuffling = false;
      _handSerial++;
      _game.startHand(_bet);
      _table.coach = null;
      if (_practiceBankroll) {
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
          _sound(BlackjackCue.deal);
        }
      });
    }
  }

  void _initialDecision() {
    if (_mode == _Mode.sharp && _game.phase == BlackjackPhase.player) {
      final run = _run;
      final quiz = run == null
          ? _table.pulses.firstPlayerDecision(_game)
          : (run.node!.stop == RunStop.elite || run.hands.isEven)
          ? _table.pulses.firstPlayerDecision(_game, immediate: true)
          : null;
      if (quiz != null) _showPulse(quiz);
    } else {
      _runDealer();
    }
  }

  void _act(BlackjackAction action) {
    if (_moving || !_game.legalActions.contains(action)) return;
    widget.feedback?.activate();
    _focus.requestFocus();
    final before = _game.shoe.dealtCards;
    final hidden = _game.dealerCards[1] == null;
    final bankroll = _game.bankroll;
    if (_run != null) _runActions.add(action);
    setState(() {
      final strategy = (_mode == _Mode.sharp || widget.stats != null)
          ? blackjackSharpPlay(_game)
          : null;
      if (widget.stats != null && strategy != null) {
        if (strategy.deviationThreshold == null) {
          _metrics.decision(BlackjackSkill.basic, action == strategy.basic);
        } else {
          _metrics.decision(
            BlackjackSkill.deviation,
            action == strategy.recommended,
          );
        }
      }
      if (_mode == _Mode.sharp && strategy != null) {
        final correct = action == strategy.recommended;
        final bonus = correct && strategy.deviationThreshold != null ? 200 : 0;
        _table.coach = (strategy: strategy, correct: correct, bonus: bonus);
        _table.trainingBonus += bonus;
      }
      _game.act(action);
    });
    if (_game.shoe.dealtCards != before) {
      _sound(BlackjackCue.deal);
      _buzz(BlackjackBuzz.light);
    }
    if (_game.bankroll < bankroll) _sound(BlackjackCue.bet);
    if (_game.phase == BlackjackPhase.settled) {
      if (hidden && _game.dealerCards[1] != null) _sound(BlackjackCue.flip);
      _handCompleted();
    } else {
      _saveBankroll();
      _runDealer();
    }
  }

  void _runDealer() {
    if (_game.phase != BlackjackPhase.dealer) return;
    if (_reduceMotion) {
      _dealerStep(() {
        while (_game.phase == BlackjackPhase.dealer) {
          _game.advanceDealer();
        }
      });
      _handCompleted();
    } else {
      _timer = Timer.periodic(const Duration(milliseconds: 215), (timer) {
        _dealerStep(_game.advanceDealer);
        if (_game.phase != BlackjackPhase.dealer) {
          timer.cancel();
          _handCompleted();
        }
      });
    }
  }

  void _dealerStep(VoidCallback advance) {
    final hidden = _game.dealerCards[1] == null;
    final before = _game.shoe.dealtCards;
    setState(advance);
    if (hidden && _game.dealerCards[1] != null) _sound(BlackjackCue.flip);
    if (_game.shoe.dealtCards != before) _sound(BlackjackCue.deal);
  }

  _Table _newTable(_Mode mode, {int? balance}) => _Table(
    BlackjackSession(
      shoe: BlackjackShoe(deckCount: mode.decks),
      startingBankroll: balance ?? highRollerStartingBankroll,
    ),
    widget.pulseSeed,
  );

  _Table _dailyTable(BlackjackDaily daily) => _Table(
    BlackjackSession(shoe: BlackjackShoe(deckCount: 4, seed: daily.seed)),
    daily.seed ^ 23857,
  );

  void _restartDaily() => setState(() {
    _tables[_mode] = _dailyTable(widget.daily!);
    _scoredDaily = false;
    _dailyFinished = false;
    _dailyComplete = false;
    _dailyScore = null;
  });

  Future<void> _reset() async {
    if (!await _leavePractice(restart: true)) return;
    setState(() => _tables[_mode] = _newTable(_mode));
    _saveBankroll();
  }

  Future<void> _switchTable(_Mode mode) async {
    if (_moving || !_game.canBet || mode == _mode) return;
    if (!await _leavePractice()) return;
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
    final outcomes = _game.results.map((result) => result.outcome).toSet();
    if (outcomes.contains(BlackjackOutcome.bust)) {
      _sound(BlackjackCue.bust);
      _buzz(BlackjackBuzz.heavy);
    }
    if (outcomes.contains(BlackjackOutcome.blackjack)) {
      _sound(BlackjackCue.blackjack);
      if (!outcomes.contains(BlackjackOutcome.bust)) {
        _buzz(BlackjackBuzz.medium);
      }
    } else if (outcomes.contains(BlackjackOutcome.win)) {
      _sound(BlackjackCue.win);
      _buzz(BlackjackBuzz.medium);
    } else if (outcomes.contains(BlackjackOutcome.loss)) {
      _sound(BlackjackCue.lose);
    } else if (outcomes.contains(BlackjackOutcome.push)) {
      _sound(BlackjackCue.push);
    }
    if (_game.results.any((result) => result.paid > result.wager) ||
        _table.trainingBonus > 0) {
      _sound(BlackjackCue.payout);
    }
    if (_run != null) {
      unawaited(_finishRunHand());
      return;
    }
    if (widget.stats != null) {
      _metrics.hands++;
      _metrics.net += _game.net + _table.trainingBonus;
    }
    if (widget.daily != null) {
      unawaited(_finishDailyHand());
      return;
    }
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

  Future<void> _finishDailyHand() async {
    final quiz = _table.pulses.runCount(
      _game.shoe,
      trueCountOnly: _metrics.hands.isEven,
    );
    if (quiz != null) await _showPulse(quiz);
    if (!mounted || _metrics.hands < BlackjackDaily.hands) return;
    await _finishDaily(complete: true);
  }

  Future<void> _finishDaily({required bool complete}) async {
    if (_dailyFinished || _leaving) return;
    if (_metrics.hands == 0) {
      Navigator.pop(context, _feel);
      return;
    }
    final daily = widget.daily!;
    final score = complete && _scoredDaily
        ? daily.score(_metrics, _game.bankroll)
        : null;
    final stamp = _now();
    setState(() => _leaving = true);
    await widget.stats!.record(
      BlackjackSessionResult(
        'daily-${stamp.microsecondsSinceEpoch}-${_resultSerial++}',
        BlackjackActivity.daily,
        stamp,
        _metrics,
        dailyKey: score == null ? null : daily.key,
        dailyScore: score,
      ),
    );
    if (!mounted) return;
    setState(() {
      _dailyScore = score;
      _dailyFinished = true;
      _dailyComplete = complete;
      _leaving = false;
    });
  }

  Future<bool> _leavePractice({
    bool restart = false,
    bool abandonHand = false,
  }) async {
    final repo = widget.stats;
    if (_leaving) return false;
    if (!_homeTable || repo == null || _metrics.hands == 0) return mounted;
    if (_moving || (!abandonHand && !_game.canBet)) return false;
    final metrics = _metrics;
    final stamp = _now();
    setState(() {
      _leaving = true;
      _table.metrics = BlackjackMetrics();
    });
    await repo.record(
      BlackjackSessionResult(
        'practice-${stamp.microsecondsSinceEpoch}-${_resultSerial++}',
        BlackjackActivity.values[_mode.index],
        stamp,
        metrics,
      ),
    );
    if (!mounted) return false;
    final proceed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          body: BlackjackSummary(
            metrics: metrics,
            title: AppLocalizations.of(context).statsSession,
            onAgain: () => Navigator.pop(context, restart),
            onHome: () => Navigator.pop(context, !restart),
          ),
        ),
      ),
    );
    if (!mounted) return false;
    setState(() => _leaving = false);
    _focus.requestFocus();
    return proceed == true;
  }

  Future<void> _openDaily() async {
    if (!await _leavePractice()) return;
    final today = _today;
    setState(() => _leaving = true);
    final scored = await widget.stats!.claimDaily(today.key);
    if (!mounted) return;
    final feel = await Navigator.of(context).push<BlackjackFeel>(
      MaterialPageRoute(
        builder: (_) => BlackjackScreen(
          daily: today,
          scoredDaily: scored,
          stats: widget.stats,
          now: widget.now,
          feedback: widget.feedback,
          initialFeel: _feel,
          saveFeel: widget.saveFeel,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _feel = feel ?? _feel;
      _leaving = false;
    });
    _focus.requestFocus();
  }

  Future<void> _goToTitle() async {
    if (_moving || !_game.canBet || !await _leavePractice() || !mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _exitShortcut() async {
    if (_moving || ModalRoute.of(context)?.isCurrent != true) return;
    if (_game.canBet) return _goToTitle();
    final text = AppLocalizations.of(context);
    final confirmed = await confirmGameExit(
      context,
      question: text.gameLeaveHand,
      exitLabel: text.gameExitToTitle,
    );
    if (!mounted ||
        !confirmed ||
        !await _leavePractice(abandonHand: true) ||
        !mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _openStats() async {
    if (!await _leavePractice() || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BlackjackStatsScreen(
          records: widget.stats!.records,
          today: _today,
          legacyBest: widget.bestRun?.call() ?? 0,
        ),
      ),
    );
    if (mounted) _focus.requestFocus();
  }

  Future<void> _finishRunHand() async {
    final run = _run!;
    setState(() => _runFinishing = true);
    if (_game.bankroll >= highRollerUnit &&
        (run.hands.isOdd || run.node!.stop == RunStop.boss)) {
      final quiz = _table.pulses.runCount(
        _game.shoe,
        trueCountOnly: run.node!.stop == RunStop.boss,
      );
      if (quiz != null) await _showPulse(quiz);
    }
    if (!mounted) return;
    final bonus = _runBonus + run.handBonus(_game) + _table.trainingBonus;
    _game.creditTrainingBonus(bonus);
    run.settle(_game, _bet, _runActions, bonus, ramp: _runRamp);
    widget.onRunChanged?.call();
    if (run.reward || run.ended) {
      Navigator.of(context).pop(_feel);
    } else {
      setState(() {
        _runFinishing = false;
        _table.trainingBonus = 0;
        if (_bet > _game.bankroll) _table.bet = highRollerUnit;
      });
    }
  }

  Future<void> _showPulse(BlackjackPulse quiz) async {
    _sound(BlackjackCue.pulseOpen);
    setState(() => _quizOpen = true);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppTheme.pulseShade,
      animationStyle: _reduceMotion ? AnimationStyle.noAnimation : null,
      builder: (_) => BlackjackPulseDialog(
        quiz: quiz,
        hint:
            _run?.perks.contains(RunPerk.hint) == true &&
                quiz.kind == BlackjackPulseKind.trueCount
            ? AppLocalizations.of(context).runCountHint
            : null,
        onAnswer: (choice, elapsed) {
          widget.feedback?.activate();
          _buzz(BlackjackBuzz.selection);
          final run = _run;
          final preserve =
              run?.answer(
                choice == quiz.answer,
                count:
                    quiz.kind != BlackjackPulseKind.bustChance &&
                    quiz.kind != BlackjackPulseKind.tenChance &&
                    quiz.kind != BlackjackPulseKind.betSize,
              ) ??
              false;
          final reward = _table.pulses.answer(
            choice,
            elapsed,
            preserveStreak: preserve,
          );
          if (widget.stats != null) {
            _metrics.pulse(
              quiz.kind,
              reward.correct,
              elapsed,
              forgiven: preserve,
            );
            if (run == null) _metrics.net += reward.chips;
          }
          _sound(reward.correct ? BlackjackCue.correct : BlackjackCue.wrong);
          if (reward.correct) {
            _buzz(BlackjackBuzz.medium);
            if (reward.streak > 1) _sound(BlackjackCue.streakUp);
            if (_game.canBet && reward.chips > 0) _sound(BlackjackCue.payout);
          }
          setState(() {
            if (run != null) {
              _runBonus += reward.chips + run.pulseBonus(reward);
            } else if (_game.canBet) {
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
    widget.feedback?.silence();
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
    final daily = widget.daily;
    final records = _homeTable ? widget.stats?.records : null;
    final today = records == null ? null : _today;
    if (_dailyFinished) {
      return Scaffold(
        body: BlackjackSummary(
          metrics: _metrics,
          title: text.statsDaily,
          subtitle: _dailyScore != null
              ? text.runScore(_dailyScore!)
              : _dailyComplete
              ? text.statsDailyPractice
              : text.statsDailyIncomplete,
          onAgain: _restartDaily,
          onHome: () => Navigator.pop(context, _feel),
        ),
      );
    }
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
    final run = _run;
    final chips = run != null
        ? [
            1000,
            2000,
            4000,
            if (run.perks.contains(RunPerk.cap)) 5000,
            8000,
            if (run.perks.contains(RunPerk.cap)) 9000,
          ]
        : _isBankroll || daily != null
        ? [for (final units in highRollerBetUnits) units * highRollerUnit]
        : _chips;
    final grade = _practiceBankroll && !_runOver
        ? (betting ? _gradeBet() : _table.wagerGrade)
        : null;
    final table = CallbackShortcuts(
      bindings: {
        if (widget.showTitleHome)
          const SingleActivator(
            LogicalKeyboardKey.escape,
            includeRepeats: false,
          ): _exitShortcut,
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
            toolbarHeight: 44,
            automaticallyImplyLeading: !widget.showTitleHome,
            leading: daily == null
                ? null
                : BackButton(
                    onPressed: betting
                        ? () => _finishDaily(complete: false)
                        : null,
                  ),
            title: Text(
              run != null
                  ? runStopLabel(text, run.node!.stop)
                  : daily != null
                  ? text.statsDaily
                  : widget.runBuilder != null
                  ? text.runPractice
                  : text.bjTitle,
              style: AppTheme.display.copyWith(fontSize: 25),
            ),
            actions: [
              if (run != null)
                TextButton(
                  onPressed: !_moving && _game.canBet
                      ? () => Navigator.of(context).pop(_feel)
                      : null,
                  child: Text(text.runMap),
                ),
              if (widget.runBuilder case final buildRun?)
                FilledButton(
                  style: forgedButtonStyle(
                    prominent: true,
                    enabled: !_moving && _game.canBet,
                  ),
                  onPressed: !_moving && _game.canBet
                      ? () async {
                          if (!await _leavePractice() || !mounted) return;
                          final feel = await Navigator.of(this.context)
                              .push<BlackjackFeel>(
                                MaterialPageRoute(
                                  builder: (_) => buildRun(_feel),
                                ),
                              );
                          if (!mounted) return;
                          if (feel != null) setState(() => _feel = feel);
                          _focus.requestFocus();
                        }
                      : null,
                  child: Text(text.runStart),
                ),
              if (widget.showTitleHome)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    maximumSize: const Size(88, 44),
                  ),
                  onPressed: betting ? _goToTitle : null,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(text.gameExitToTitle),
                  ),
                ),
            ],
          ),
          body: DecoratedBox(
            decoration: const BoxDecoration(gradient: AppTheme.tableBackdrop),
            child: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: LayoutBuilder(
                    builder: (_, viewport) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (records != null && today != null)
                            BannerPlate(
                              fill: AppTheme.tableWood,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextButton(
                                      onPressed: betting ? _openDaily : null,
                                      child: Text(
                                        records.played(today.key)
                                            ? text.statsDailyDone
                                            : records.attempted(today.key)
                                            ? text.statsDailyPractice
                                            : text.statsDailyReady,
                                        style: AppTheme.display,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: TextButton(
                                      onPressed: betting ? _openStats : null,
                                      child: Text(text.bjStatsTitle),
                                    ),
                                  ),
                                  if (_metrics.hands > 0)
                                    Flexible(
                                      child: TextButton(
                                        onPressed: betting
                                            ? _leavePractice
                                            : null,
                                        child: Text(text.statsEnd),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          BannerPlate(
                            fill: AppTheme.tableWood,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: PopupMenuButton<_Mode>(
                                          tooltip: text.bjTables,
                                          enabled: betting && _homeTable,
                                          onSelected: _switchTable,
                                          itemBuilder: (_) => [
                                            for (final mode in _Mode.values)
                                              PopupMenuItem(
                                                value: mode,
                                                child: Text(
                                                  _modeName(text, mode),
                                                ),
                                              ),
                                          ],
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 8,
                                            ),
                                            child: Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    daily != null
                                                        ? (_scoredDaily
                                                              ? text.statsDailyScored
                                                              : text.statsDailyPractice)
                                                        : run == null
                                                        ? _modeName(text, _mode)
                                                        : runStopLabel(
                                                            text,
                                                            run.node!.stop,
                                                          ),
                                                    style: AppTheme.display
                                                        .copyWith(fontSize: 15),
                                                  ),
                                                ),
                                                const Icon(
                                                  Icons.arrow_drop_down,
                                                  size: 17,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: TweenAnimationBuilder<int>(
                                          key: ValueKey(_table),
                                          tween: IntTween(end: _game.bankroll),
                                          duration: _reduceMotion
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 250,
                                                ),
                                          builder: (_, balance, _) =>
                                              TableCounter(
                                                icon: Icons.monetization_on,
                                                label: text.bjBankroll(
                                                  _money(text, balance),
                                                ),
                                                color: AppTheme.cardIvory,
                                              ),
                                        ),
                                      ),
                                      PopupMenuButton<_FeelOption>(
                                        tooltip: text.bjFeedback,
                                        onSelected: _toggleFeel,
                                        itemBuilder: (_) => [
                                          CheckedPopupMenuItem(
                                            value: _FeelOption.sound,
                                            checked: _feel.sound,
                                            child: Text(
                                              _feel.sound
                                                  ? text.bjSoundOn
                                                  : text.bjSoundOff,
                                            ),
                                          ),
                                          CheckedPopupMenuItem(
                                            value: _FeelOption.haptics,
                                            checked: _feel.haptics,
                                            child: Text(
                                              _feel.haptics
                                                  ? text.bjHapticsOn
                                                  : text.bjHapticsOff,
                                            ),
                                          ),
                                        ],
                                        child: SizedBox(
                                          width: 40,
                                          height: 36,
                                          child: Icon(
                                            _feel.sound
                                                ? Icons.volume_up
                                                : Icons.volume_off,
                                            color: AppTheme.cardIvory,
                                            size: 19,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (daily != null)
                                        Text(
                                          text.runHands(
                                            _metrics.hands,
                                            BlackjackDaily.hands,
                                          ),
                                        ),
                                      TableCounter(
                                        icon: Icons.diamond,
                                        label: text.bjStreak(
                                          pulses.streak,
                                          pulses.multiplier,
                                        ),
                                        color: AppTheme.cardGem,
                                      ),
                                      if (run != null)
                                        Text(
                                          text.runHands(
                                            run.hands,
                                            run.handGoal,
                                          ),
                                        ),
                                      if (run != null &&
                                          run.bankrollGoal > highRollerUnit)
                                        Text(
                                          text.runGoal(
                                            _money(text, run.bankrollGoal),
                                          ),
                                        ),
                                      if (run != null && run.perks.isNotEmpty)
                                        for (final perk in run.perks)
                                          Tooltip(
                                            message: run.perkLevel(perk) == 2
                                                ? text.runUpgraded(
                                                    runPerkLabel(text, perk),
                                                  )
                                                : runPerkLabel(text, perk),
                                            child: const Icon(
                                              Icons.auto_awesome,
                                              size: 14,
                                            ),
                                          ),
                                      if (run?.perks.contains(RunPerk.ledger) ==
                                          true)
                                        Text(
                                          text.runLedger(
                                            _game.shoe.acesExposed,
                                            _game.shoe.tenValuesExposed,
                                          ),
                                        ),
                                      if (reward != null)
                                        Text(
                                          text.bjRewards(
                                            '+${_money(text, reward.speedBonus)}',
                                            '+${_money(text, reward.chips)}',
                                          ),
                                          style: theme.textTheme.labelSmall,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _StageReaction(
                            shake:
                                settled &&
                                !_shuffling &&
                                !_reduceMotion &&
                                _game.results.any(
                                  (item) =>
                                      item.outcome == BlackjackOutcome.bust,
                                ),
                            child: AnimatedContainer(
                              duration: _reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 250),
                              height: math.max(
                                hands.length > 1
                                    ? 565.0
                                    : (viewport.maxHeight < 625
                                          ? 330.0
                                          : 390.0),
                                math.min(
                                  math.max(530.0, viewport.maxWidth * 1.12),
                                  viewport.maxHeight -
                                      (betting
                                          ? (_isBankroll ? 347 : 240)
                                          : (_isBankroll || coach != null
                                                ? 244
                                                : 207)),
                                ),
                              ),
                              decoration: BoxDecoration(
                                gradient: AppTheme.tableStage,
                                boxShadow: [
                                  if (settled && net > 0 && !_shuffling)
                                    const BoxShadow(
                                      color: Color(0x55FFD740),
                                      blurRadius: 15,
                                    ),
                                ],
                              ),
                              child: ClipRect(
                                child: LayoutBuilder(
                                  builder: (_, stage) => Stack(
                                    children: [
                                      const Positioned.fill(
                                        child: RepaintBoundary(
                                          child: CustomPaint(
                                            painter: StageMural(),
                                          ),
                                        ),
                                      ),
                                      if (_shuffling)
                                        Center(
                                          child: Text(
                                            text.bjShuffling,
                                            style: AppTheme.display.copyWith(
                                              fontSize: 28,
                                            ),
                                          ),
                                        )
                                      else ...[
                                        Positioned(
                                          top: 12,
                                          left: 14,
                                          right: 14,
                                          child: _CardRow(
                                            key: ValueKey((
                                              _table,
                                              _handSerial,
                                              'dealer',
                                            )),
                                            title: text.bjDealer,
                                            cards: dealerCards,
                                            originY: stage.maxHeight - 101,
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 8,
                                          left: 23,
                                          right: 23,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (hands.isEmpty)
                                                const SizedBox.shrink(),
                                              for (final (i, hand)
                                                  in hands.indexed)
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
                                                      ? hand
                                                      : hand
                                                            .take(
                                                              (beat + 1) ~/ 2,
                                                            )
                                                            .toList(),
                                                  fan: true,
                                                  compact: hands.length > 1,
                                                  originY:
                                                      hands.length > 1 && i == 0
                                                      ? 193
                                                      : 100,
                                                  active:
                                                      legal.isNotEmpty &&
                                                      _game.activeHand == i,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      Positioned(
                                        left: 3,
                                        bottom: 6,
                                        child: TablePile(
                                          label: text.bjShoe(
                                            _game.shoe.shoeNumber,
                                          ),
                                          count: NumberFormat.decimalPattern(
                                            text.localeName,
                                          ).format(_game.shoe.remaining),
                                        ),
                                      ),
                                      Positioned(
                                        right: 3,
                                        bottom: 6,
                                        child: TablePile(
                                          label: text.bjDiscard(
                                            _game.shoe.discardedCards,
                                          ),
                                          count: NumberFormat.decimalPattern(
                                            text.localeName,
                                          ).format(_game.shoe.discardedCards),
                                          filled:
                                              _game.shoe.discardedCards > 0 &&
                                              !_shuffling,
                                        ),
                                      ),
                                      if (_mode.decks == 4)
                                        Positioned(
                                          right: 5,
                                          top: stage.maxHeight * .52,
                                          width: 132,
                                          child: _DiscardTray(
                                            count: _game.shoe.discardedCards,
                                          ),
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
                          if (betting && _runOver && run == null) ...[
                            Text(text.bjRunOver(_money(text, _game.bankroll))),
                            FilledButton(
                              onPressed: _reset,
                              child: Text(text.bjRestartRun),
                            ),
                          ] else if (betting) ...[
                            const SizedBox(height: 8),
                            Text(text.bjBet),
                            if (_isBankroll || daily != null)
                              Text(text.bjBetRamp),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final chip in chips)
                                  ChoiceChip(
                                    label: Text(_money(text, chip)),
                                    selected: _bet == chip,
                                    onSelected: chip <= _game.bankroll
                                        ? (_) => _selectChip(chip)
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
                                style: forgedButtonStyle(
                                  prominent: true,
                                  enabled: _canDeal,
                                ),
                                onPressed: _canDeal ? _deal : null,
                                child: Text(text.bjDeal),
                              ),
                            if (_practiceBankroll)
                              TextButton(
                                onPressed: _reset,
                                child: Text(text.bjResetRun),
                              ),
                          ] else ...[
                            const SizedBox(height: 8),
                            Row(
                              spacing: 5,
                              children: [
                                for (final (action, label) in [
                                  (BlackjackAction.hit, text.bjHit),
                                  (BlackjackAction.doubleDown, text.bjDouble),
                                  (BlackjackAction.split, text.bjSplit),
                                  (BlackjackAction.stand, text.bjStand),
                                ])
                                  Expanded(
                                    flex: action == BlackjackAction.stand
                                        ? 15
                                        : 10,
                                    child: OutlinedButton(
                                      style: forgedButtonStyle(
                                        prominent:
                                            action == BlackjackAction.stand,
                                        enabled: legal.contains(action),
                                      ),
                                      onPressed: legal.contains(action)
                                          ? () => _act(action)
                                          : null,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(label),
                                      ),
                                    ),
                                  ),
                              ],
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
      ),
    );
    if (daily == null && !widget.showTitleHome) return table;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !betting) return;
        if (widget.showTitleHome) {
          unawaited(_goToTitle());
        } else {
          unawaited(_finishDaily(complete: false));
        }
      },
      child: table,
    );
  }
}

class _Table {
  _Table(this.game, int? pulseSeed, {int initialStreak = 0})
    : pulses = BlackjackPulseSession(
        seed: pulseSeed,
        initialStreak: initialStreak,
      );

  final BlackjackSession game;
  BlackjackMetrics metrics = BlackjackMetrics();
  BlackjackPulseSession pulses;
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(text.bjTray),
          ),
          const SizedBox(height: 3),
          Row(
            spacing: 3,
            children: [
              for (var deck = 0; deck < 4; deck++)
                Expanded(
                  child: LinearProgressIndicator(
                    value: ((count - 52 * deck) / 52).clamp(0.0, 1.0),
                    color: AppTheme.gold,
                    backgroundColor: AppTheme.background,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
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
    this.compact = false,
    required this.originY,
  });

  final String title;
  final List<Card?> cards;
  final bool fan;
  final bool active;
  final bool compact;
  final double originY;

  @override
  Widget build(BuildContext context) {
    final shown = cards.whereType<Card>().toList();
    final text = AppLocalizations.of(context);
    final value = blackjackValue(shown);
    final width = fan ? (compact ? 84.0 : 108.0) : 94.0;
    return Column(
      children: [
        BannerPlate(
          fill: active ? AppTheme.ember : AppTheme.tableWood,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 3),
            child: Text(
              shown.isEmpty ? title : text.bjTotal(title, value.total),
              style: AppTheme.display.copyWith(
                color: active ? AppTheme.cardIvory : AppTheme.cardBrass,
                fontSize: 19,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: width * 1.34 + (fan ? 19 : 0),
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
                    left: _slot(bounds.maxWidth, i, cards.length, fan, width),
                    top: 0,
                    child: TableCardMotion(
                      width: width,
                      card: card,
                      angle: fan ? _spread(i, cards.length) * .036 : 0,
                      lift: fan
                          ? math.pow(_spread(i, cards.length), 2).toDouble() *
                                .09
                          : 0,
                      origin: Offset(
                        6 - _slot(bounds.maxWidth, i, cards.length, fan, width),
                        originY,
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

double _slot(double width, int i, int count, bool fan, double cardWidth) {
  final step = math.min(
    fan ? cardWidth * .61 : cardWidth + 7,
    (width - cardWidth) / math.max(1, count - 1),
  );
  return (width - cardWidth) / 2 + (i - (count - 1) / 2) * step;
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
              final discard = Offset(
                bounds.maxWidth - 91,
                bounds.maxHeight - 135,
              );
              final start = Offset(
                _slot(bounds.maxWidth, index, count, fan, 108),
                fan ? bounds.maxHeight - 166 : 55,
              );
              final fromDiscard = shuffle && t > .4;
              final phase = shuffle
                  ? (fromDiscard ? (t - .4) / .6 : t / .4)
                  : t;
              final progress = Curves.easeInOutCubic.transform(phase);
              final offset = Offset.lerp(
                fromDiscard ? discard : start,
                fromDiscard ? Offset(-10, discard.dy) : discard,
                progress,
              )!;
              return Transform.translate(
                offset: offset - Offset(0, math.sin(progress * math.pi) * 16),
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
