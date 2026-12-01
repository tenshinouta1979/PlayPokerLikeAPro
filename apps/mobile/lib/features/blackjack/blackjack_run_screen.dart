import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../data/blackjack_run_store.dart';
import '../../data/blackjack_stats_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'blackjack_feedback.dart';
import 'blackjack_run_labels.dart';
import 'blackjack_screen.dart';
import 'blackjack_stats_screen.dart';
import 'blackjack_table_art.dart';

class BlackjackRunScreen extends StatefulWidget {
  const BlackjackRunScreen({
    super.key,
    required this.store,
    required this.feel,
    this.feedback,
    this.saveFeel,
    this.stats,
    this.now,
  });

  final BlackjackRunStore store;
  final BlackjackFeel feel;
  final BlackjackFeedback? feedback;
  final Future<void> Function(BlackjackFeel)? saveFeel;
  final BlackjackStatsRepository? stats;
  final DateTime Function()? now;

  @override
  State<BlackjackRunScreen> createState() => _BlackjackRunScreenState();
}

class _BlackjackRunScreenState extends State<BlackjackRunScreen> {
  static const _short = bool.fromEnvironment('BLACKJACK_SHORT_RUN');
  late var _feel = widget.feel;
  BlackjackRun? get _run => widget.store.run;

  @override
  void initState() {
    super.initState();
    if (_run == null) {
      _newRun();
      unawaited(widget.store.save());
    } else if (_run!.ended) {
      _record(_run!, scored: !_run!.short);
    }
  }

  void _change(VoidCallback action) {
    setState(action);
    _checkpoint();
  }

  void _checkpoint() {
    unawaited(widget.store.save());
    final run = _run;
    if (run != null && run.ended) _record(run, scored: !run.short);
  }

  void _record(BlackjackRun run, {required bool scored}) {
    final stats = widget.stats;
    if (stats == null || run.metrics.hands == 0) return;
    unawaited(
      stats.record(
        BlackjackSessionResult(
          run.statsId ?? 'run-${run.seed}',
          BlackjackActivity.run,
          (widget.now?.call() ?? DateTime.now()).toUtc(),
          run.metrics,
          runScore: scored ? run.score : null,
        ),
      ),
    );
  }

  void _newRun() {
    final seed = _short ? 100 : Random().nextInt(0x7fffffff);
    widget.store.run = BlackjackRun(
      seed,
      short: _short,
      statsId: 'run-$seed-${DateTime.now().microsecondsSinceEpoch}',
    );
  }

  void _start() => _change(_newRun);

  void _pick(BlackjackRun run, RunPerk perk) {
    widget.feedback?.activate();
    if (_feel.sound) widget.feedback?.play(BlackjackCue.payout);
    if (_feel.haptics) widget.feedback?.vibrate(BlackjackBuzz.selection);
    _change(() => run.choose(perk));
  }

  Future<void> _table(BlackjackRun run) async {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final feel = await Navigator.of(context).push<BlackjackFeel>(
      PageRouteBuilder(
        transitionDuration: reduce
            ? Duration.zero
            : const Duration(milliseconds: 250),
        pageBuilder: (_, _, _) => PopScope(
          canPop: false,
          child: BlackjackScreen(
            run: run,
            onRunChanged: _checkpoint,
            stats: widget.stats,
            feedback: widget.feedback,
            initialFeel: _feel,
            saveFeel: (feel) async {
              _feel = feel;
              await widget.saveFeel?.call(feel);
            },
            pokerBuilder: (_) => const SizedBox.shrink(),
          ),
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
    if (mounted) setState(() => _feel = feel ?? _feel);
  }

  Future<void> _abandon(AppLocalizations t) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.runAbandonQuestion),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.runCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.runAbandon),
          ),
        ],
      ),
    );
    if (mounted && confirm == true) {
      final run = _run!;
      _record(run, scored: false);
      _change(() => widget.store.run = null);
      if (widget.stats != null && run.metrics.hands > 0) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (context) => Scaffold(
              body: BlackjackSummary(
                metrics: run.metrics,
                title: t.runDefeat,
                onAgain: () {
                  Navigator.pop(context);
                  _start();
                },
                onHome: () {
                  Navigator.pop(context);
                  Navigator.pop(this.context, _feel);
                },
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final run = _run;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final currency = NumberFormat.simpleCurrency(
      locale: t.localeName,
      name: 'USD',
      decimalDigits: 0,
    );
    String money(int cents) => currency.format(cents / 100);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.runTitle, style: AppTheme.display.copyWith(fontSize: 24)),
        leading: BackButton(onPressed: () => Navigator.pop(context, _feel)),
        actions: [
          if (run != null && !run.ended)
            TextButton(onPressed: () => _abandon(t), child: Text(t.runAbandon)),
        ],
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.tableBackdrop),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  BannerPlate(
                    fill: AppTheme.tableWood,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Wrap(
                        spacing: 12,
                        children: [
                          Text(
                            t.runBest(widget.store.best),
                            style: AppTheme.display,
                          ),
                          if (run != null)
                            Text(
                              t.bjBankroll(money(run.chips)),
                              style: AppTheme.display,
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      child: run == null
                          ? Center(
                              key: const ValueKey('start'),
                              child: _button(t.runStart, _start),
                            )
                          : run.ended
                          ? _summary(t, run)
                          : run.reward || (run.node != null && !run.isTable)
                          ? _choices(t, run, money)
                          : _map(t, run),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback? action) => FilledButton(
    style: forgedButtonStyle(prominent: true, enabled: action != null),
    onPressed: action,
    child: Text(label, textAlign: TextAlign.center),
  );

  Widget _summary(AppLocalizations t, BlackjackRun run) => Center(
    key: const ValueKey('summary'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          Text(
            run.won ? t.runVictory : t.runDefeat,
            style: AppTheme.display.copyWith(fontSize: 32),
          ),
          Text(t.runFloors(run.cleared, run.floors)),
          Text(t.runAccuracy(run.countAccuracy, run.wagerAccuracy)),
          if (widget.stats == null)
            Text(t.runStreak(run.bestStreak))
          else
            BlackjackMetricsView(metrics: run.metrics, compact: true),
          Text(
            t.runScore(run.score),
            style: AppTheme.display.copyWith(fontSize: 25),
          ),
          Wrap(
            spacing: 10,
            children: [
              _button(widget.stats == null ? t.runStart : t.statsAgain, _start),
              if (widget.stats != null)
                TextButton(
                  onPressed: () => Navigator.pop(context, _feel),
                  child: Text(t.statsHome),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _choices(
    AppLocalizations t,
    BlackjackRun run,
    String Function(int) money,
  ) {
    final shop = !run.reward && run.node?.stop == RunStop.shop;
    final cards = run.reward || shop;
    final offers = run.offers;
    return Center(
      key: ValueKey((run.cleared, run.reward)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(
              run.reward ? t.runChoosePerk : runStopLabel(t, run.node!.stop),
              style: AppTheme.display.copyWith(fontSize: 26),
            ),
            if (cards) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  for (final perk in offers)
                    Expanded(
                      child: _perkCard(
                        t,
                        perk,
                        shop ? money(run.price(perk)) : null,
                        !shop || run.chips - run.price(perk) >= highRollerUnit
                            ? () => _pick(run, perk)
                            : null,
                      ),
                    ),
                ],
              ),
              if (shop || offers.isEmpty)
                TextButton(
                  onPressed: () => _change(
                    () => shop ? run.service(false) : run.skipReward(),
                  ),
                  child: Text(t.runSkip),
                ),
            ] else if (run.node?.stop == RunStop.rest) ...[
              _button(
                t.runRecover(money(run.restRecovery)),
                () => _change(() => run.service(false)),
              ),
              for (final perk in run.restUpgrades)
                _button(
                  t.runUpgrade(runPerkLabel(t, perk)),
                  () => _change(() => run.upgrade(perk)),
                ),
            ] else ...[
              _button(t.runSafe, () => _change(() => run.service(false))),
              _button(t.runRisk, () => _change(() => run.service(true))),
            ],
          ],
        ),
      ),
    );
  }

  Widget _perkCard(
    AppLocalizations t,
    RunPerk perk,
    String? price,
    VoidCallback? pick,
  ) {
    final (name, detail) = runPerkCopy(t, perk);
    return FilledButton(
      onPressed: pick,
      style: forgedButtonStyle(prominent: false, enabled: pick != null)
          .copyWith(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 7, vertical: 12),
            ),
          ),
      child: SizedBox(
        height: 138,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 5,
          children: [
            const Icon(Icons.auto_awesome, color: AppTheme.cardBrass),
            Text(
              name,
              textAlign: TextAlign.center,
              style: AppTheme.display.copyWith(fontSize: 14),
            ),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
            if (price != null) Text(price),
          ],
        ),
      ),
    );
  }

  Widget _map(AppLocalizations t, BlackjackRun run) => Column(
    key: ValueKey(('map', run.cleared)),
    children: [
      if (run.node != null) _button(t.runResume, () => _table(run)),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          children: [
            for (var floor = 0; floor < run.floors; floor++)
              SizedBox(
                height: 94,
                child: LayoutBuilder(
                  builder: (_, bounds) {
                    final width = bounds.maxWidth / 3;
                    return Stack(
                      children: [
                        if (floor + 1 < run.floors)
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _Paths(
                                run.row(floor).map((n) => n.lane).toList(),
                                run.row(floor + 1).map((n) => n.lane).toList(),
                              ),
                            ),
                          ),
                        for (final node in run.row(floor))
                          Positioned(
                            left: node.lane * width + 3,
                            top: 4,
                            width: width - 6,
                            child: _node(t, run, node),
                          ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _node(AppLocalizations t, BlackjackRun run, RunNode node) {
    final active = run.reachable(node);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 300),
      tween: Tween(begin: active && !reduce ? .87 : 1, end: 1),
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: FilledButton(
        onPressed: !active
            ? null
            : () {
                _change(() => run.enter(node));
                if (run.isTable) unawaited(_table(run));
              },
        style: forgedButtonStyle(prominent: active, enabled: active).copyWith(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              switch (node.stop) {
                RunStop.rest => Icons.local_fire_department,
                RunStop.event => Icons.question_mark,
                RunStop.shop => Icons.storefront,
                RunStop.boss || RunStop.elite => Icons.local_police,
                _ => Icons.style,
              },
              size: 18,
              color: active ? AppTheme.cardIvory : AppTheme.cardBrass,
            ),
            Text(
              runStopLabel(t, node.stop),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _Paths extends CustomPainter {
  const _Paths(this.from, this.to);
  final List<int> from, to;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = AppTheme.cardBrass.withValues(alpha: .55)
      ..strokeWidth = 2;
    for (final a in from) {
      for (final b in to.where((b) => (b - a).abs() <= 1)) {
        canvas.drawLine(
          Offset((a + .5) * size.width / 3, 33),
          Offset((b + .5) * size.width / 3, size.height),
          pen,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Paths oldDelegate) => true;
}
