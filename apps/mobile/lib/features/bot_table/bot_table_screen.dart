import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart' as engine;

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../shared/playing_card.dart';
import 'bot_table_controller.dart';
import 'bot_table_result.dart';
import 'bot_table_text.dart';

class BotTableScreen extends StatefulWidget {
  const BotTableScreen({
    super.key,
    this.createController = BotTableController.new,
  });

  final BotTableController Function() createController;

  @override
  State<BotTableScreen> createState() => _BotTableScreenState();
}

class _BotTableScreenState extends State<BotTableScreen> {
  late final _controller = widget.createController()..addListener(_onTurn);
  bool _showHud = true;
  int? _raiseTarget;
  int _presentedHand = 0;

  @override
  void initState() {
    super.initState();
    _onTurn();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTurn() {
    final view = _controller.view;
    if (!view.complete || _presentedHand == view.number) return;
    _presentedHand = view.number;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.isCurrentOf(context) != false) _showResult();
    });
  }

  Future<void> _showResult() async {
    final next = await showModalBottomSheet<BotTableContinuation>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .82,
        child: BotTableResult(controller: _controller),
      ),
    );
    if (!mounted || next == null) return;
    _controller.next(
      rebuy: next == BotTableContinuation.rebuy,
      reset: next == BotTableContinuation.reset,
    );
  }

  void _play(engine.PlayerAction action) {
    setState(() => _raiseTarget = null);
    _controller.act(action);
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(text.botTableTitle),
        actions: [
          Tooltip(
            message: _showHud ? text.botHudHide : text.botHudShow,
            child: TextButton.icon(
              onPressed: () => setState(() => _showHud = !_showHud),
              icon: const Icon(Icons.insights, size: 18),
              label: Text(_showHud ? text.botHudOn : text.botHudOff),
              style: TextButton.styleFrom(
                foregroundColor: _showHud ? AppTheme.gold : null,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final view = _controller.view;
            final hero = view.seats[engine.BotTableSession.hero];
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(text.botHand(view.number)),
                              Text(
                                text.botBlinds(
                                  engine.BotTableSession.smallBlind,
                                  engine.BotTableSession.bigBlind,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _Table(view: view),
                          if (_showHud) ...[
                            const SizedBox(height: 10),
                            _CoachHud(
                              view: view,
                              analysis: _controller.heroAnalysis,
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final card
                                      in hero.hand?.holeCards ??
                                          const <engine.Card>[])
                                    PlayingCard(card: card, compact: true),
                                ],
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${text.botHero} · ${positionName(text, hero.position)}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    Text(chips(text, hero.stack)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: _actions(text, view),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _actions(AppLocalizations text, engine.BotTableView view) {
    if (view.complete) {
      return FilledButton(onPressed: _showResult, child: Text(text.botReview));
    }
    if (_controller.failed) {
      return OutlinedButton(
        onPressed: _controller.advance,
        child: Text(text.botTryAgain),
      );
    }
    if (!_controller.ready) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(view.heroTurn ? text.botCalculating : text.botThinking),
        ),
      );
    }
    final legal = view.legal!;
    final betting = legal.aggression == engine.ActionType.bet;
    final target = _raiseTarget;
    if (target != null) {
      final min = legal.minTo!;
      final max = legal.maxTo!;
      final value = chips(text, target);
      final caption = betting ? text.botBetTo(value) : text.botRaiseTo(value);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            caption,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: AppTheme.gold),
          ),
          Slider(
            value: target.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            semanticFormatterCallback: (value) => chips(text, value.round()),
            onChanged: min == max
                ? null
                : (value) => setState(() => _raiseTarget = value.round()),
          ),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final percentage in [33, 75])
                OutlinedButton(
                  onPressed: () => setState(
                    () => _raiseTarget = view.targetForPotFraction(
                      percentage / 100,
                    ),
                  ),
                  child: Text(text.botPotShortcut(percentage)),
                ),
              OutlinedButton(
                onPressed: () => setState(() => _raiseTarget = max),
                child: Text(text.botAllIn),
              ),
            ],
          ),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _raiseTarget = null),
                child: Text(text.botCancelSizing),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () => _play(
                    betting
                        ? engine.PlayerAction.bet(target)
                        : engine.PlayerAction.raiseTo(target),
                  ),
                  child: Text(caption),
                ),
              ),
            ],
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text.botYourTurn, style: const TextStyle(color: AppTheme.gold)),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _play(const engine.PlayerAction.fold()),
                child: Text(text.botFold),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FilledButton(
                onPressed: () => _play(
                  legal.canCheck
                      ? const engine.PlayerAction.check()
                      : const engine.PlayerAction.call(),
                ),
                child: Text(
                  legal.canCheck
                      ? text.botCheck
                      : text.botCall(chips(text, legal.toCall)),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton(
                onPressed: legal.aggression == null
                    ? null
                    : () => setState(() => _raiseTarget = legal.minTo),
                child: Text(betting ? text.botBet : text.botRaise),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.view});

  final engine.BotTableView view;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final latest = {for (final action in view.actions) action.seat: action};
    Widget seat(int index) => _Opponent(
      name: playerName(text, index),
      seat: view.seats[index],
      acting: view.actor == index,
      last: latest[index],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          AppTheme.positive.withValues(alpha: .06),
          AppTheme.surface,
        ),
        borderRadius: BorderRadius.circular(38),
        border: Border.all(color: AppTheme.positive.withValues(alpha: .25)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final i in [2, 3, 4]) Expanded(child: seat(i)),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: seat(1)),
                Expanded(
                  child: Center(
                    child: Column(
                      children: [
                        Text(
                          streetName(text, view.street),
                          style: theme.textTheme.labelLarge,
                        ),
                        if (!view.complete)
                          Text(
                            text.botPot(chips(text, view.pot)),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppTheme.gold,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: seat(5)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 5,
              runSpacing: 5,
              children: [
                for (var i = 0; i < 5; i++)
                  if (i < view.board.length)
                    PlayingCard(
                      key: ValueKey(view.board[i]),
                      card: view.board[i],
                      compact: true,
                    )
                  else
                    ExcludeSemantics(
                      child: Container(
                        width: 48,
                        height: 60,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: const Icon(Icons.remove, size: 15),
                      ),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Opponent extends StatelessWidget {
  const _Opponent({
    required this.name,
    required this.seat,
    required this.acting,
    required this.last,
  });

  final String name;
  final engine.TableSeat seat;
  final bool acting;
  final engine.TableAction? last;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      children: [
        AnimatedOpacity(
          opacity: seat.sittingOut || seat.hand!.folded ? .3 : 1,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: Column(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: acting ? AppTheme.gold : AppTheme.surface,
                foregroundColor: acting
                    ? AppTheme.background
                    : theme.colorScheme.onSurface,
                child: const Icon(Icons.smart_toy_outlined, size: 17),
              ),
              Text(
                name,
                style: theme.textTheme.titleSmall,
                textAlign: TextAlign.center,
              ),
              Text(
                seat.sittingOut ? text.botSittingOut : chips(text, seat.stack),
                style: theme.textTheme.labelMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: last == null
              ? const SizedBox(height: 22)
              : DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 3,
                      horizontal: 6,
                    ),
                    child: Text(
                      playName(text, last!),
                      style: theme.textTheme.labelSmall,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _CoachHud extends StatelessWidget {
  const _CoachHud({required this.view, required this.analysis});

  final engine.BotTableView view;
  final engine.HeroAnalysis? analysis;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        child: Row(
          children: [
            for (final (label, value) in [
              (
                text.botEquity,
                analysis == null
                    ? text.botNoValue
                    : equity(text, analysis!.equity),
              ),
              (
                text.botPotOdds,
                view.potOdds == null
                    ? text.botNoValue
                    : equity(text, view.potOdds!),
              ),
              (
                text.botOuts,
                analysis?.improvementCards == null
                    ? text.botNoValue
                    : chips(text, analysis!.improvementCards!),
              ),
            ])
              Expanded(
                child: Column(
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelMedium,
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      value,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppTheme.gold,
                      ),
                    ),
                  ],
                ),
              ),
            Tooltip(
              message: text.botHudNote,
              child: const Icon(Icons.info_outline, size: 17),
            ),
          ],
        ),
      ),
    );
  }
}
