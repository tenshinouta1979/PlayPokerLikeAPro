import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart' hide Card;

import '../../data/daily_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../counting/counting_controller.dart';
import '../counting/counting_progress.dart';
import '../counting/counting_screen.dart';
import '../counting/counting_text.dart';
import '../daily/daily_banner.dart';
import '../equity/equity_controller.dart';
import '../equity/equity_screen.dart';
import '../equity/equity_text.dart';
import '../hi_lo/hi_lo_screen.dart';
import '../ranges/range_screen.dart';
import '../ranges/range_text.dart';

class TrainScreen extends StatefulWidget {
  const TrainScreen({
    super.key,
    required this.progress,
    required this.sessionFactory,
    required this.equityPuzzleFactory,
    required this.effect,
    required this.active,
    this.daily,
  });
  final CountingProgressController progress;
  final CountingSessionFactory? sessionFactory;
  final EquityPuzzleFactory? equityPuzzleFactory;
  final CountingEffect effect;
  final bool active;
  final DailyRepository? daily;

  @override
  State<TrainScreen> createState() => _TrainScreenState();
}

class _TrainScreenState extends State<TrainScreen> {
  final _currentKey = GlobalKey();
  CountingStage? _lastCurrent;
  Timer? _heartbeat;
  int? _lastHearts;
  int? _lastStreak;
  bool _firstStageLayout = true;

  @override
  void initState() {
    super.initState();
    _heartbeat = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.active &&
          (_lastHearts != widget.progress.energy.hearts ||
              _lastStreak != widget.progress.streak)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    super.dispose();
  }

  void _scrollTo(CountingStage? next) {
    if (next == _lastCurrent || !widget.active) return;
    _lastCurrent = next;
    if (_firstStageLayout && widget.daily != null) {
      _firstStageLayout = false;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final stageContext = _currentKey.currentContext;
      if (stageContext != null) {
        Scrollable.ensureVisible(
          stageContext,
          alignment: .5,
          duration: const Duration(milliseconds: 300),
        );
      }
    });
  }

  Future<void> _start(CountingStage stage) async {
    if (widget.progress.energy.hearts == 0) {
      await _showHearts();
      return;
    }
    final factory =
        widget.sessionFactory ??
        (stage, clock) => CountingSession(stage, clock: clock);
    final session = factory(stage, widget.progress.clock);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CountingScreen(
          session: session,
          progress: widget.progress,
          effect: widget.effect,
        ),
      ),
    );
  }

  Future<void> _showHearts() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _HeartsSheet(progress: widget.progress),
  );

  Future<void> _startEquity(EquityStage stage) async {
    if (widget.progress.energy.hearts == 0) {
      await _showHearts();
      return;
    }
    final text = AppLocalizations.of(context);
    final mode = await showDialog<EquityMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(text.equitySelectMode),
        children: [
          for (final (mode, title, detail) in [
            (EquityMode.practice, text.equityPractice, text.equityPracticeHint),
            (EquityMode.exam, text.equityExam, text.equityExamHint),
          ])
            ListTile(
              title: Text(title),
              subtitle: Text(detail),
              onTap: () => Navigator.pop(context, mode),
            ),
        ],
      ),
    );
    if (mode == null || !mounted) return;
    final factory = widget.equityPuzzleFactory ?? EquityPuzzleCatalog.generate;
    final puzzles = factory(stage);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EquityScreen(
          puzzles: puzzles,
          mode: mode,
          progress: widget.progress,
        ),
      ),
    );
  }

  Future<void> _startHiLo(HiLoStage stage) async {
    if (widget.progress.energy.hearts == 0) {
      await _showHearts();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => HiLoScreen(
          stage: stage,
          progress: widget.progress,
          effect: widget.effect,
        ),
      ),
    );
  }

  Future<void> _startRange(RangeStage stage) async {
    if (widget.progress.energy.hearts == 0) {
      await _showHearts();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RangeScreen(
          puzzle: RangePuzzle.forStage(stage),
          progress: widget.progress,
          effect: widget.effect,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final progress = widget.progress;
    return ListenableBuilder(
      listenable: progress,
      builder: (context, _) {
        if (progress.loading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (progress.loadFailed) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(text.loadProgressError),
                TextButton(
                  onPressed: progress.load,
                  child: Text(text.retryAction),
                ),
              ],
            ),
          );
        }
        final next = progress.nextStage;
        _scrollTo(next);
        final hearts = _lastHearts = progress.energy.hearts;
        final streak = _lastStreak = progress.streak;
        return SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.local_fire_department_outlined,
                                color: AppTheme.gold,
                              ),
                              const SizedBox(width: 6),
                              Flexible(child: Text(text.streakDays(streak))),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: TextButton.icon(
                            onPressed: _showHearts,
                            icon: const Icon(
                              Icons.favorite,
                              color: AppTheme.negative,
                            ),
                            label: Text(
                              text.heartCount(hearts, EnergyMeter.maximum),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (progress.saveFailed)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(text.saveProgressError),
                          TextButton(
                            onPressed: progress.retrySave,
                            child: Text(text.retryAction),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            text.trainTitle,
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            text.countingDeckSizes(
                              CountingStage.mini.cards.length,
                              CountingStage.half.cards.length,
                              CountingStage.full.cards.length,
                            ),
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 20),
                          if (widget.daily case final repository?)
                            DailyBanner(
                              repository: repository,
                              active: widget.active,
                            ),
                          Text(
                            text.chapterOne,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          for (final stage in CountingStage.values) ...[
                            if (stage.index > 0)
                              const Align(
                                child: SizedBox(
                                  height: 12,
                                  child: VerticalDivider(width: 1),
                                ),
                              ),
                            _StageTile(
                              key: stage == next
                                  ? _currentKey
                                  : ValueKey(stage),
                              stage: stage,
                              stars: progress.starsFor(stage),
                              current: stage == next,
                              onStart: progress.isUnlocked(stage)
                                  ? () => _start(stage)
                                  : null,
                            ),
                          ],
                          const SizedBox(height: 20),
                          if (!progress.equityUnlocked)
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.lock_outline),
                                title: Text(text.chapterTwo),
                                subtitle: Text(text.chapterTwoLocked),
                              ),
                            )
                          else ...[
                            Text(
                              text.chapterTwo,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 10),
                            for (final stage in EquityStage.values)
                              Card(
                                child: ListTile(
                                  leading: Icon(
                                    progress.isEquityUnlocked(stage)
                                        ? Icons.calculate_outlined
                                        : Icons.lock_outline,
                                    color: progress.nextEquityStage == stage
                                        ? AppTheme.gold
                                        : null,
                                  ),
                                  title: Text(equityStageLabel(text, stage)),
                                  subtitle: Text(
                                    !progress.isEquityUnlocked(stage)
                                        ? text.stageLocked
                                        : progress.equityGrade(stage) == null
                                        ? text.stageCurrent
                                        : text.starsEarned(
                                            progress.equityGrade(stage)!.stars,
                                            3,
                                          ),
                                  ),
                                  onTap: progress.isEquityUnlocked(stage)
                                      ? () => _startEquity(stage)
                                      : null,
                                ),
                              ),
                          ],
                          const SizedBox(height: 20),
                          if (!progress.hiLoUnlocked)
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.lock_outline),
                                title: Text(text.chapterThree),
                                subtitle: Text(text.chapterThreeLocked),
                              ),
                            )
                          else ...[
                            Text(
                              text.chapterThree,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 10),
                            for (final stage in HiLoStage.values)
                              Card(
                                child: ListTile(
                                  leading: Icon(
                                    progress.isHiLoUnlocked(stage)
                                        ? Icons.style_outlined
                                        : Icons.lock_outline,
                                  ),
                                  title: Text(text.hiLoDecks(stage.deckCount)),
                                  subtitle: Text(
                                    !progress.isHiLoUnlocked(stage)
                                        ? text.stageLocked
                                        : progress.hiLoStarsFor(stage) == 0
                                        ? text.stageCurrent
                                        : text.starsEarned(
                                            progress.hiLoStarsFor(stage),
                                            3,
                                          ),
                                  ),
                                  onTap: progress.isHiLoUnlocked(stage)
                                      ? () => _startHiLo(stage)
                                      : null,
                                ),
                              ),
                          ],
                          const SizedBox(height: 20),
                          if (!progress.rangesUnlocked)
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.lock_outline),
                                title: Text(text.rangeTitle),
                                subtitle: Text(text.rangeLocked),
                              ),
                            )
                          else ...[
                            Text(
                              text.rangeTitle,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 10),
                            for (final stage in RangeStage.values)
                              Card(
                                child: ListTile(
                                  leading: Icon(
                                    progress.isRangeUnlocked(stage)
                                        ? Icons.grid_on
                                        : Icons.lock_outline,
                                  ),
                                  title: Text(rangeStageLabel(text, stage)),
                                  subtitle: Text(
                                    !progress.isRangeUnlocked(stage)
                                        ? text.stageLocked
                                        : progress.rangeStarsFor(stage) == 0
                                        ? text.stageCurrent
                                        : text.starsEarned(
                                            progress.rangeStarsFor(stage),
                                            3,
                                          ),
                                  ),
                                  onTap: progress.isRangeUnlocked(stage)
                                      ? () => _startRange(stage)
                                      : null,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StageTile extends StatelessWidget {
  const _StageTile({
    super.key,
    required this.stage,
    required this.stars,
    required this.current,
    required this.onStart,
  });
  final CountingStage stage;
  final int stars;
  final bool current;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locked = onStart == null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey(stage),
      tween: Tween(begin: 0, end: 1),
      duration: current && !disableAnimations
          ? const Duration(milliseconds: 2400)
          : Duration.zero,
      builder: (context, value, child) => Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          side: current
              ? BorderSide(
                  color: AppTheme.gold.withValues(
                    alpha: .65 + .35 * math.sin(value * math.pi * 3).abs(),
                  ),
                  width: 2,
                )
              : BorderSide.none,
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      ),
      child: ListTile(
        onTap: onStart,
        leading: Icon(
          locked ? Icons.lock_outline : Icons.style_outlined,
          color: locked ? null : AppTheme.gold,
        ),
        title: Text(
          stageLabel(text, stage),
          style: theme.textTheme.titleMedium,
        ),
        subtitle: Text(
          locked
              ? text.stageLocked
              : current
              ? text.stageCurrent
              : text.starsEarned(stars, 3),
        ),
        trailing: locked
            ? null
            : TextButton(
                onPressed: onStart,
                child: Text(current ? text.stageStart : text.stageReplay),
              ),
      ),
    );
  }
}

class _HeartsSheet extends StatefulWidget {
  const _HeartsSheet({required this.progress});
  final CountingProgressController progress;

  @override
  State<_HeartsSheet> createState() => _HeartsSheetState();
}

class _HeartsSheetState extends State<_HeartsSheet> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final state = widget.progress.energy;
    final remaining = state.refillsAt?.difference(widget.progress.clock());
    final seconds = remaining == null
        ? 0
        : (remaining.inMilliseconds / 1000).ceil();
    final number = NumberFormat('00', text.localeName);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text.heartsTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(text.heartCount(state.hearts, EnergyMeter.maximum)),
            const SizedBox(height: 8),
            Text(
              remaining == null
                  ? text.heartsFull
                  : text.nextHeart(
                      '${number.format(seconds ~/ 60)}:${number.format(seconds % 60)}',
                    ),
            ),
            if (state.hearts == 0) Text(text.noHearts),
            const SizedBox(height: 8),
            Text(text.heartsRule),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(text.closeAction),
            ),
          ],
        ),
      ),
    );
  }
}
