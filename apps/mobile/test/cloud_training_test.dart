import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/data/daily_repository.dart';
import 'package:poker_mind_pro/data/synced_progress.dart';
import 'package:poker_mind_pro/data/training_cloud.dart';
import 'package:poker_mind_pro/features/counting/counting_progress.dart';
import 'package:poker_mind_pro/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'poker_navigation.dart';

class _Preferences extends Fake implements SharedPreferencesAsync {
  final _data = <String, Object>{};

  @override
  Future<String?> getString(String key) async => _data[key] as String?;
  @override
  Future<List<String>?> getStringList(String key) async =>
      _data[key] as List<String>?;
  @override
  Future<void> setString(String key, String value) async => _data[key] = value;
  @override
  Future<void> setStringList(String key, List<String> value) async =>
      _data[key] = value;
}

class _Cloud
    implements DailyCloud, ProgressCloud, AccountService, LeaderboardService {
  bool online = true;
  String? email;
  final attempts = <String, DailyAttempt>{};
  final scores = <String, int>{};

  void _connected() {
    if (!online) throw Exception('Unavailable');
  }

  @override
  Future<DailySpec> puzzle(String day) async {
    _connected();
    return (stage: EquityStage.outs, seed: 0);
  }

  @override
  Future<DailyStats> stats(String day) async {
    _connected();
    return (correctRate: 42.0, averageCorrectMs: 12500.0);
  }

  @override
  Future<DailyAttempt?> attempt(String day) async {
    _connected();
    return attempts[day];
  }

  @override
  Future<DailyAttempt> submitAttempt(String day, DailyAttempt attempt) async {
    _connected();
    return attempts.putIfAbsent(day, () => attempt);
  }

  @override
  Future<Map<String, int>> stages() async {
    _connected();
    return Map.of(scores);
  }

  @override
  Future<void> saveStages(Map<String, int> newScores) async {
    _connected();
    scores.addAll(newScores);
  }

  @override
  Future<TrainingAccount> account() async =>
      const TrainingAccount(AccountKind.anonymous);

  @override
  Future<void> requestEmailCode(String email) async => this.email = email;

  @override
  Future<TrainingAccount> verifyEmailCode(String email, String code) async {
    if (email != this.email || code != '123456') {
      throw Exception('Invalid code');
    }
    return TrainingAccount(AccountKind.linked, email: this.email);
  }

  @override
  Future<List<LeaderboardEntry>> leaderboard() async {
    _connected();
    return [(rank: 1, points: 5, dailySolved: 2)];
  }
}

void main() {
  test(
    'Offline progress is preserved and reconciles the best score per stage',
    () async {
      final cloud = _Cloud()..online = false;
      final local = LocalCountingProgressRepository(_Preferences());
      final repository = SyncedProgressRepository(local, cloud);
      final progress = CountingProgress(
        stars: {CountingStage.mini: 3},
        equityGrades: {EquityStage.outs: PuzzleGrade.b},
        hiLoStars: {HiLoStage.oneDeck: 3},
        rangeStars: {RangeStage.earlyOpen: 3},
        streak: 4,
      );
      await repository.save(progress);
      expect((await repository.load()).stars, progress.stars);
      expect((await local.load()).hiLoStars, progress.hiLoStars);
      expect((await local.load()).rangeStars, progress.rangeStars);
      expect(cloud.scores, isEmpty);

      cloud.online = true;
      cloud.scores.addAll({
        'counting.mini': 1,
        'equity.outs': PuzzleGrade.s.index,
        'hilo.oneDeck': 2,
        'hilo.twoDecks': 2,
        'range.earlyOpen': 1,
        'range.buttonOpen': 2,
      });
      final merged = await SyncedProgressRepository(local, cloud).load();
      expect(merged.stars[CountingStage.mini], 3);
      expect(merged.equityGrades[EquityStage.outs], PuzzleGrade.s);
      expect(merged.hiLoStars, {HiLoStage.oneDeck: 3, HiLoStage.twoDecks: 2});
      expect(merged.rangeStars, {
        RangeStage.earlyOpen: 3,
        RangeStage.buttonOpen: 2,
      });
      expect(merged.streak, 4);
      expect(cloud.scores['counting.mini'], 3);
      expect(cloud.scores['hilo.oneDeck'], 3);
      expect(cloud.scores['range.earlyOpen'], 3);
    },
  );

  test(
    'A fallback attempt survives restarts and is not uploaded as official',
    () async {
      final cloud = _Cloud()..online = false;
      final prefs = _Preferences();
      var time = DateTime.utc(2026, 5, 20, 23);
      DailyRepository create() =>
          DailyRepository(prefs, cloud: cloud, clock: () => time);
      final repository = create();
      final daily = await repository.load();
      expect(daily.official, isFalse);
      expect((await create().load()).puzzle.hero, daily.puzzle.hero);
      final result = await repository.submit(
        daily,
        daily.puzzle.exactAnswer,
        const Duration(seconds: 8),
      );
      expect(result.attempt?.correct, isTrue);
      cloud.online = true;
      final restored = await create().load();
      expect(restored.attempt, result.attempt);
      expect(restored.stats, isNull);
      expect(cloud.attempts, isEmpty);
      time = time.add(const Duration(hours: 1));
      expect((await create().load()).attempt, isNull);
    },
  );

  test(
    'A cached official attempt syncs after reconnecting and cannot be replaced',
    () async {
      final cloud = _Cloud();
      final repository = DailyRepository(
        _Preferences(),
        cloud: cloud,
        clock: () => DateTime.utc(2026, 5, 20),
      );
      final daily = await repository.load();
      expect(daily.official, isTrue);
      cloud.online = false;
      final cached = await repository.load();
      final attempt = (await repository.submit(
        cached,
        0,
        const Duration(seconds: 9),
      )).attempt;
      expect(cached.spec, daily.spec);
      expect(cloud.attempts, isEmpty);
      cloud.online = true;
      await repository.load();
      final retried = await repository.submit(
        daily,
        daily.puzzle.exactAnswer,
        Duration.zero,
      );
      expect(retried.attempt, attempt);
      expect(cloud.attempts[daily.day], attempt);
    },
  );

  testWidgets(
    'Daily shows community rate, accepts one answer and shows time comparison',
    (tester) async {
      final cloud = _Cloud();
      final repository = DailyRepository(_Preferences(), cloud: cloud);
      await tester.pumpWidget(PokerMindApp(daily: repository));
      await openPoker(tester);
      expect(
        find.text('Community correct rate: 42%').hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.text('Take the challenge'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lock answer'));
      await tester.pumpAndSettle();
      expect(find.text('Average correct time: 12.5 s'), findsOneWidget);
      expect(find.text('Lock answer'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('View your result'));
      await tester.pumpAndSettle();
      expect(find.text('Lock answer'), findsNothing);
    },
  );

  testWidgets('Profile links an anonymous account and Stats displays ranks', (
    tester,
  ) async {
    final cloud = _Cloud();
    await tester.pumpWidget(PokerMindApp(accounts: cloud, leaderboard: cloud));
    await openPoker(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Anonymous account'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'player@example.com');
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Link email'));
    await tester.pumpAndSettle();
    expect(find.text('Email linked'), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Stats'));
    await tester.pumpAndSettle();
    expect(find.text('Rank 1'), findsOneWidget);
    expect(
      find.text('5 training points · 2 daily puzzles solved'),
      findsOneWidget,
    );
  });
}
