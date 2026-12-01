import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/blackjack_feel_settings.dart';
import 'data/blackjack_run_store.dart';
import 'data/blackjack_stats_repository.dart';
import 'data/daily_repository.dart';
import 'data/high_roller_bankroll.dart';
import 'data/supabase_training.dart';
import 'data/synced_progress.dart';
import 'data/training_cloud.dart';
import 'features/blackjack/blackjack_feedback.dart';
import 'features/blackjack/blackjack_run_screen.dart';
import 'features/blackjack/blackjack_screen.dart';
import 'features/bot_table/bot_table_screen.dart';
import 'features/counting/counting_controller.dart';
import 'features/counting/counting_progress.dart';
import 'features/equity/equity_controller.dart';
import 'features/navigation/training_shell.dart';
import 'l10n/generated/app_localizations.dart';
import 'theme/app_theme.dart';
import 'theme/web_viewport.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = SharedPreferencesAsync();
  final local = LocalCountingProgressRepository(preferences);
  final highRoller = HighRollerBankroll(preferences);
  final bankroll = await highRoller.load();
  final feelSettings = BlackjackFeelSettings(preferences);
  final feel = await feelSettings.load();
  final runs = BlackjackRunStore(preferences);
  final stats = LocalBlackjackStatsRepository(preferences);
  await Future.wait([runs.load(), stats.load()]);
  final cloud = await SupabaseTraining.configured();
  runApp(
    PokerMindApp(
      progressRepository: cloud == null
          ? local
          : SyncedProgressRepository(local, cloud),
      daily: DailyRepository(preferences, cloud: cloud),
      accounts: cloud,
      leaderboard: cloud,
      highRollerBalance: bankroll,
      saveHighRoller: highRoller.save,
      blackjackFeedback: DeviceBlackjackFeedback(),
      blackjackFeel: feel,
      saveBlackjackFeel: feelSettings.save,
      blackjackRuns: runs,
      blackjackStats: stats,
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
    this.daily,
    this.accounts,
    this.leaderboard,
    this.countingEffect = countingHaptics,
    this.blackjackSession,
    this.highRollerBalance,
    this.saveHighRoller,
    this.blackjackFeedback,
    this.blackjackFeel = defaultBlackjackFeel,
    this.saveBlackjackFeel,
    this.blackjackRuns,
    this.blackjackStats,
  });

  final CountingProgressRepository? progressRepository;
  final Clock? clock;
  final CountingSessionFactory? sessionFactory;
  final EquityPuzzleFactory? equityPuzzleFactory;
  final CountingEffect countingEffect;
  final DailyRepository? daily;
  final AccountService? accounts;
  final LeaderboardService? leaderboard;
  final BlackjackSession? blackjackSession;
  final int? highRollerBalance;
  final Future<void> Function(int)? saveHighRoller;
  final BlackjackFeedback? blackjackFeedback;
  final BlackjackFeel blackjackFeel;
  final Future<void> Function(BlackjackFeel)? saveBlackjackFeel;
  final BlackjackRunStore? blackjackRuns;
  final BlackjackStatsRepository? blackjackStats;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.dark,
      builder: kIsWeb ? (context, child) => WebViewport(child: child!) : null,
      home: BlackjackScreen(
        session: blackjackSession,
        highRollerBalance: highRollerBalance,
        saveHighRoller: saveHighRoller,
        feedback: blackjackFeedback,
        initialFeel: blackjackFeel,
        saveFeel: saveBlackjackFeel,
        stats: blackjackStats,
        now: clock,
        bestRun: () => blackjackRuns?.best ?? 0,
        runBuilder: blackjackRuns == null
            ? null
            : (feel) => BlackjackRunScreen(
                store: blackjackRuns!,
                feel: feel,
                feedback: blackjackFeedback,
                saveFeel: saveBlackjackFeel,
                stats: blackjackStats,
                now: clock,
              ),
        pokerBuilder: (feel) => BotTableScreen(
          feedback: blackjackFeedback,
          initialFeel: feel,
          saveFeel: saveBlackjackFeel,
          trainingBuilder: (_) => TrainingShell(
            repository: progressRepository,
            clock: clock,
            sessionFactory: sessionFactory,
            equityPuzzleFactory: equityPuzzleFactory,
            effect: countingEffect,
            daily: daily,
            accounts: accounts,
            leaderboard: leaderboard,
          ),
        ),
      ),
    );
  }
}
