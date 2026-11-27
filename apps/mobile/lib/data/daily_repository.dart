import 'dart:async';
import 'dart:convert';

import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'training_cloud.dart';

final class DailyPuzzle {
  DailyPuzzle({
    required this.day,
    required this.spec,
    required this.official,
    this.attempt,
    this.stats,
  });

  final String day;
  final DailySpec spec;
  final bool official;
  final DailyAttempt? attempt;
  final DailyStats? stats;
  late final EquityPuzzle puzzle = EquityPuzzleCatalog.daily(
    spec.stage,
    spec.seed,
  );
}

final class DailyRepository {
  DailyRepository(this._preferences, {this._cloud, Clock? clock})
    : _clock = clock ?? DateTime.now;

  final SharedPreferencesAsync _preferences;
  final DailyCloud? _cloud;
  final Clock _clock;
  static const _prefix = 'daily.puzzle.v1.';
  Future<void> _queue = Future.value();

  String get today => _clock().toUtc().toIso8601String().substring(0, 10);

  Future<T> _serialized<T>(Future<T> Function() work) {
    final next = _queue.then((_) => work());
    _queue = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<T?> _online<T>(Future<T?> Function() work) async {
    if (_cloud == null) return null;
    try {
      return await work().timeout(const Duration(seconds: 3));
    } on Exception {
      return null;
    }
  }

  Future<DailyPuzzle> load() => _serialized(() async {
    final day = today;
    final cached = await _read(day);
    final pending = await _preferences.getStringList('${_prefix}pending') ?? [];
    final (remote, previous, stats) = await (
      _online(() => _cloud!.puzzle(day)),
      _online(() => _cloud!.attempt(day)),
      _online(() => _cloud!.stats(day)),
    ).wait;
    final official = remote ?? (cached?.official == true ? cached!.spec : null);
    DailyPuzzle daily;
    if (official != null && previous != null) {
      daily = DailyPuzzle(
        day: day,
        spec: official,
        official: true,
        attempt: previous,
        stats: stats,
      );
    } else if (cached?.attempt != null) {
      daily = DailyPuzzle(
        day: day,
        spec: cached!.spec,
        official: cached.official,
        attempt: cached.attempt,
        stats: cached.official ? stats : null,
      );
    } else if (official != null) {
      daily = DailyPuzzle(
        day: day,
        spec: official,
        official: true,
        stats: stats,
      );
    } else {
      final days = DateTime.parse(
        '${day}T00:00:00Z',
      ).difference(DateTime.utc(2026)).inDays;
      final stages = EquityStage.values;
      daily = DailyPuzzle(
        day: day,
        official: false,
        spec: (stage: stages[days % stages.length], seed: days),
      );
    }
    if (daily.official) await _write(daily);
    if (pending.isNotEmpty) _scheduleFlush();
    return daily;
  });

  Future<DailyPuzzle> submit(DailyPuzzle daily, double guess, Duration time) =>
      _serialized(() async {
        final existing = await _read(daily.day);
        if (existing?.attempt != null) {
          return DailyPuzzle(
            day: existing!.day,
            spec: existing.spec,
            official: existing.official,
            attempt: existing.attempt,
            stats: existing.official ? daily.stats : null,
          );
        }
        if (daily.day != today) throw Exception('This daily puzzle expired.');
        final result = DailyPuzzle(
          day: daily.day,
          spec: daily.spec,
          official: daily.official,
          stats: daily.stats,
          attempt: (
            guess: guess,
            correct: daily.puzzle.grade(guess) == PuzzleGrade.s,
            elapsedMs: time.inMilliseconds.clamp(0, 3600000),
          ),
        );
        if (result.official) {
          final pending =
              await _preferences.getStringList('${_prefix}pending') ?? [];
          await _preferences.setStringList(
            '${_prefix}pending',
            {...pending, daily.day}.toList(),
          );
        }
        await _write(result);
        if (result.official) _scheduleFlush();
        return result;
      });

  void _scheduleFlush() =>
      unawaited(_serialized(_flush).then<void>((_) {}, onError: (Object _) {}));

  Future<void> _flush() async {
    final pending = await _preferences.getStringList('${_prefix}pending') ?? [];
    final remaining = <String>[];
    for (final day in pending) {
      final cached = await _read(day);
      if (cached?.attempt == null) continue;
      final uploaded = await _online(
        () => _cloud!.submitAttempt(day, cached!.attempt!),
      );
      if (uploaded == null) {
        remaining.add(day);
      } else if (uploaded != cached!.attempt) {
        await _write(
          DailyPuzzle(
            day: day,
            spec: cached.spec,
            official: true,
            attempt: uploaded,
          ),
        );
      }
    }
    await _preferences.setStringList('${_prefix}pending', remaining);
  }

  Future<DailyPuzzle?> _read(String day) async {
    final raw = await _preferences.getString('$_prefix$day');
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return DailyPuzzle(
      day: day,
      official: data['official'] as bool,
      spec: (
        stage: EquityStage.values.byName(data['stage'] as String),
        seed: data['seed'] as int,
      ),
      attempt: data['guess'] == null
          ? null
          : (
              guess: (data['guess'] as num).toDouble(),
              correct: data['correct'] as bool,
              elapsedMs: data['elapsedMs'] as int,
            ),
    );
  }

  Future<void> _write(DailyPuzzle daily) => _preferences.setString(
    '$_prefix${daily.day}',
    jsonEncode({
      'official': daily.official,
      'stage': daily.spec.stage.name,
      'seed': daily.spec.seed,
      'guess': daily.attempt?.guess,
      'correct': daily.attempt?.correct,
      'elapsedMs': daily.attempt?.elapsedMs,
    }),
  );
}
