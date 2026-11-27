import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/counting/counting_controller.dart';
import 'features/counting/counting_progress.dart';
import 'features/equity/equity_controller.dart';
import 'features/navigation/training_shell.dart';
import 'l10n/generated/app_localizations.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    PokerMindApp(
      progressRepository: LocalCountingProgressRepository(
        SharedPreferencesAsync(),
      ),
    ),
  );
}

class PokerMindApp extends StatelessWidget {
  const PokerMindApp({
    super.key,
    this.progressRepository,
    this.clock,
    this.sessionFactory,
    this.equityPuzzleFactory,
    this.countingEffect = countingHaptics,
  });

  final CountingProgressRepository? progressRepository;
  final Clock? clock;
  final CountingSessionFactory? sessionFactory;
  final EquityPuzzleFactory? equityPuzzleFactory;
  final CountingEffect countingEffect;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.dark,
      home: TrainingShell(
        repository: progressRepository,
        clock: clock,
        sessionFactory: sessionFactory,
        equityPuzzleFactory: equityPuzzleFactory,
        effect: countingEffect,
      ),
    );
  }
}
