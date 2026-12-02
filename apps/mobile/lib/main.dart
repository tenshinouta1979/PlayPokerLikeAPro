import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/blackjack_feel_settings.dart';
import 'data/blackjack_run_store.dart';
import 'data/blackjack_stats_repository.dart';
import 'data/daily_repository.dart';
import 'data/high_roller_bankroll.dart';
import 'data/poker_beginner_progress.dart';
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
import 'features/navigation/browser_history_stub.dart'
    if (dart.library.js_interop) 'features/navigation/browser_history_web.dart';
import 'features/navigation/game_title_screen.dart';
import 'features/navigation/training_shell.dart';
import 'l10n/generated/app_localizations.dart';
import 'theme/app_theme.dart';
import 'theme/web_viewport.dart';

const _languagePreference = 'app.language';

Future<void> main() async {
  disableBrowserHistory();
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = SharedPreferencesAsync();
  final language = await preferences.getString(_languagePreference);
  final local = LocalCountingProgressRepository(preferences);
  final highRoller = HighRollerBankroll(preferences);
  final bankroll = await highRoller.load();
  final feelSettings = BlackjackFeelSettings(preferences);
  final feel = await feelSettings.load();
  final runs = BlackjackRunStore(preferences);
  final stats = LocalBlackjackStatsRepository(preferences);
  final pokerProgress = PokerBeginnerProgress(preferences);
  await Future.wait([runs.load(), stats.load(), pokerProgress.load()]);
  final cloud = await SupabaseTraining.configured();
  runApp(
    PokerMindApp(
      initialLanguage: language,
      saveLanguage: (language) =>
          preferences.setString(_languagePreference, language),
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
      pokerProgress: pokerProgress,
      blackjackStats: stats,
    ),
  );
}

class PokerMindApp extends StatefulWidget {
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
    this.pokerProgress,
    this.initialLanguage,
    this.saveLanguage,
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
  final PokerBeginnerProgress? pokerProgress;
  final String? initialLanguage;
  final Future<void> Function(String)? saveLanguage;
  final int? highRollerBalance;
  final Future<void> Function(int)? saveHighRoller;
  final BlackjackFeedback? blackjackFeedback;
  final BlackjackFeel blackjackFeel;
  final Future<void> Function(BlackjackFeel)? saveBlackjackFeel;
  final BlackjackRunStore? blackjackRuns;
  final BlackjackStatsRepository? blackjackStats;

  @override
  State<PokerMindApp> createState() => _PokerMindAppState();
}

class _PokerMindAppState extends State<PokerMindApp> {
  late var _feel = widget.blackjackFeel;
  late var _bankroll = widget.highRollerBalance;
  late Locale? _locale = switch (widget.initialLanguage) {
    'en' => const Locale('en'),
    'ko' => const Locale('ko'),
    _ => null,
  };

  void _setLanguage(String language) {
    setState(() => _locale = Locale(language));
    widget.saveLanguage?.call(language).catchError((Object _) {});
  }

  Future<void> _saveFeel(BlackjackFeel feel) async {
    _feel = feel;
    await widget.saveBlackjackFeel?.call(feel);
  }

  Future<void> _saveBankroll(int balance) async {
    _bankroll = balance;
    await widget.saveHighRoller?.call(balance);
  }

  Future<void> _openGame(BuildContext context, TitleGame game) async {
    final feedback = widget.blackjackFeedback;
    feedback?.activate();
    if (_feel.sound) feedback?.play(BlackjackCue.flip);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 230);
    await Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (_, _, _) => switch (game) {
          TitleGame.blackjack => _blackjack(),
          TitleGame.poker => _poker(),
        },
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  Widget _blackjack() => BlackjackScreen(
    session: widget.blackjackSession,
    highRollerBalance: _bankroll,
    saveHighRoller: _saveBankroll,
    feedback: widget.blackjackFeedback,
    initialFeel: _feel,
    saveFeel: _saveFeel,
    stats: widget.blackjackStats,
    now: widget.clock,
    bestRun: () => widget.blackjackRuns?.best ?? 0,
    showTitleHome: true,
    runBuilder: switch (widget.blackjackRuns) {
      final store? => (feel) => BlackjackRunScreen(
        store: store,
        feel: feel,
        feedback: widget.blackjackFeedback,
        saveFeel: _saveFeel,
        stats: widget.blackjackStats,
        now: widget.clock,
      ),
      null => null,
    },
  );

  Widget _poker() => BotTableScreen(
    beginnerProgress: widget.pokerProgress,
    feedback: widget.blackjackFeedback,
    initialFeel: _feel,
    saveFeel: _saveFeel,
    trainingBuilder: (_) => TrainingShell(
      repository: widget.progressRepository,
      clock: widget.clock,
      sessionFactory: widget.sessionFactory,
      equityPuzzleFactory: widget.equityPuzzleFactory,
      effect: widget.countingEffect,
      daily: widget.daily,
      accounts: widget.accounts,
      leaderboard: widget.leaderboard,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: _locale,
      theme: AppTheme.dark,
      builder: kIsWeb ? (context, child) => WebViewport(child: child!) : null,
      home: GameTitleScreen(onSelect: _openGame, onLanguage: _setLanguage),
    );
  }
}
