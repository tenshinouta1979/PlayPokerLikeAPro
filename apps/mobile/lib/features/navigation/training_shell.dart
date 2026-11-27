import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../practice/practice_screen.dart';
import '../profile/profile_screen.dart';
import '../stats/stats_screen.dart';
import '../train/train_screen.dart';

class TrainingShell extends StatefulWidget {
  const TrainingShell({super.key});

  @override
  State<TrainingShell> createState() => _TrainingShellState();
}

class _TrainingShellState extends State<TrainingShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(text.appTitle)),
      body: IndexedStack(
        index: _index,
        children: const [
          TrainScreen(),
          PracticeScreen(),
          StatsScreen(),
          ProfileScreen(),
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
