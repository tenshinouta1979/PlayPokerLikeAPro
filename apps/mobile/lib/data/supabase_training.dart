import 'dart:async';

import 'package:poker_engine/poker_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'training_cloud.dart';

final class SupabaseTraining
    implements AccountService, ProgressCloud, DailyCloud, LeaderboardService {
  SupabaseTraining(this._db);

  final SupabaseClient _db;
  Future<User>? _signingIn;
  static const _timeout = Duration(seconds: 4);

  static Future<SupabaseTraining?> configured() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (url.isEmpty || key.isEmpty) return null;
    try {
      final instance = await Supabase.initialize(
        url: url,
        publishableKey: key,
        authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
      );
      final training = SupabaseTraining(instance.client);
      unawaited(training.account());
      return training;
    } on Exception {
      return null;
    }
  }

  Future<User> _user() async {
    final current = _db.auth.currentUser;
    if (current != null) return current;
    return (_signingIn ??= _signIn()).timeout(_timeout);
  }

  Future<User> _signIn() async {
    try {
      final response = await _db.auth.signInAnonymously();
      return response.user!;
    } finally {
      _signingIn = null;
    }
  }

  TrainingAccount _account(User user) => user.isAnonymous
      ? const TrainingAccount(AccountKind.anonymous)
      : TrainingAccount(AccountKind.linked, email: user.email);

  @override
  Future<TrainingAccount> account() async {
    try {
      final user = await _user();
      await _db
          .from('profiles')
          .upsert({'user_id': user.id}, ignoreDuplicates: true)
          .timeout(_timeout);
      return _account(user);
    } on Exception {
      final current = _db.auth.currentUser;
      return current == null
          ? const TrainingAccount(AccountKind.offline)
          : _account(current);
    }
  }

  @override
  Future<void> requestEmailCode(String email) async {
    await _user();
    await _db.auth.updateUser(UserAttributes(email: email)).timeout(_timeout);
  }

  @override
  Future<TrainingAccount> verifyEmailCode(String email, String code) async {
    final original = await _user();
    final response = await _db.auth
        .verifyOTP(email: email, token: code, type: OtpType.emailChange)
        .timeout(_timeout);
    final user = response.user;
    if (user == null || user.id != original.id || user.isAnonymous) {
      throw Exception('Email verification did not link the account.');
    }
    return _account(user);
  }

  @override
  Future<Map<String, int>> stages() async {
    final user = await _user();
    final rows = await _db
        .from('stage_progress')
        .select('stage,score')
        .eq('user_id', user.id)
        .timeout(_timeout);
    return {
      for (final row in rows) row['stage'] as String: row['score'] as int,
    };
  }

  @override
  Future<void> saveStages(Map<String, int> scores) async {
    final user = await _user();
    await _db
        .from('stage_progress')
        .upsert([
          for (final entry in scores.entries)
            {'user_id': user.id, 'stage': entry.key, 'score': entry.value},
        ])
        .timeout(_timeout);
  }

  @override
  Future<DailySpec?> puzzle(String day) async {
    final row = await _db
        .from('daily_puzzles')
        .select('stage,seed')
        .eq('puzzle_day', day)
        .maybeSingle()
        .timeout(_timeout);
    if (row == null) return null;
    return (
      stage: EquityStage.values.byName(row['stage'] as String),
      seed: row['seed'] as int,
    );
  }

  @override
  Future<DailyStats?> stats(String day) async {
    final row = await _db
        .from('daily_puzzle_stats')
        .select('correct_rate,average_correct_ms')
        .eq('puzzle_day', day)
        .maybeSingle()
        .timeout(_timeout);
    if (row == null) return null;
    return (
      correctRate: (row['correct_rate'] as num).toDouble(),
      averageCorrectMs: (row['average_correct_ms'] as num?)?.toDouble(),
    );
  }

  @override
  Future<DailyAttempt?> attempt(String day) async {
    final user = await _user();
    final row = await _db
        .from('daily_puzzle_attempts')
        .select('guess,correct,elapsed_ms')
        .eq('user_id', user.id)
        .eq('puzzle_day', day)
        .maybeSingle()
        .timeout(_timeout);
    if (row == null) return null;
    return (
      guess: (row['guess'] as num).toDouble(),
      correct: row['correct'] as bool,
      elapsedMs: row['elapsed_ms'] as int,
    );
  }

  @override
  Future<DailyAttempt> submitAttempt(String day, DailyAttempt attempt) async {
    final user = await _user();
    await _db
        .from('daily_puzzle_attempts')
        .upsert({
          'user_id': user.id,
          'puzzle_day': day,
          'guess': attempt.guess,
          'correct': attempt.correct,
          'elapsed_ms': attempt.elapsedMs,
        }, ignoreDuplicates: true)
        .timeout(_timeout);
    return (await this.attempt(day))!;
  }

  @override
  Future<List<LeaderboardEntry>> leaderboard() async {
    final rows = await _db
        .from('leaderboard')
        .select('rank,points,daily_solved')
        .order('rank', ascending: true)
        .limit(25)
        .timeout(_timeout);
    return [
      for (final row in rows)
        (
          rank: row['rank'] as int,
          points: row['points'] as int,
          dailySolved: row['daily_solved'] as int,
        ),
    ];
  }
}
