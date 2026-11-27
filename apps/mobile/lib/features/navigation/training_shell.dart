import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../data/daily_repository.dart';
import '../../data/training_cloud.dart';
import '../../l10n/generated/app_localizations.dart';
import '../counting/counting_controller.dart';
import '../counting/counting_progress.dart';
import '../equity/equity_controller.dart';
import '../practice/practice_screen.dart';
import '../profile/profile_screen.dart';
import '../stats/stats_screen.dart';
import '../train/train_screen.dart';

class TrainingShell extends StatefulWidget {
  const TrainingShell({
    super.key,
    required this.repository,
    required this.clock,
    required this.sessionFactory,
    required this.equityPuzzleFactory,
    required this.effect,
    this.daily,
    this.accounts,
    this.leaderboard,
  });

  final CountingProgressRepository? repository;
  final Clock? clock;
  final CountingSessionFactory? sessionFactory;
  final EquityPuzzleFactory? equityPuzzleFactory;
  final CountingEffect effect;
  final DailyRepository? daily;
  final AccountService? accounts;
  final LeaderboardService? leaderboard;

  @override
  State<TrainingShell> createState() => _TrainingShellState();
}

class _TrainingShellState extends State<TrainingShell> {
  int _index = 0;
  late final CountingProgressController _progress;

  @override
  void initState() {
    super.initState();
    _progress = CountingProgressController(
      widget.repository ?? MemoryCountingProgressRepository(),
      clock: widget.clock,
    )..load();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(text.appTitle)),
      body: IndexedStack(
        index: _index,
        children: [
          TrainScreen(
            progress: _progress,
            sessionFactory: widget.sessionFactory,
            equityPuzzleFactory: widget.equityPuzzleFactory,
            effect: widget.effect,
            active: _index == 0,
            daily: widget.daily,
          ),
          const PracticeScreen(),
          StatsScreen(service: widget.leaderboard, active: _index == 2),
          ProfileScreen(service: widget.accounts, active: _index == 3),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.track_changes),
            label: text.trainTab,
          ),
          NavigationDestination(
            icon: const Icon(Icons.style_outlined),
            label: text.practiceTab,
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart),
            label: text.statsTab,
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: text.profileTab,
          ),
        ],
      ),
    );
  }
}
