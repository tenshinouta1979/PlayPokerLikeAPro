import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class CountingProgress {
  CountingProgress({
    this.energy = const EnergyState(),
    Map<CountingStage, int> stars = const {},
    Map<EquityStage, PuzzleGrade> equityGrades = const {},
    Map<HiLoStage, int> hiLoStars = const {},
    Map<RangeStage, int> rangeStars = const {},
    this.streak = 0,
    this.lastDay,
  }) : stars = Map.unmodifiable(stars),
       equityGrades = Map.unmodifiable(equityGrades),
       hiLoStars = Map.unmodifiable(hiLoStars),
       rangeStars = Map.unmodifiable(rangeStars);

  final EnergyState energy;
  final Map<CountingStage, int> stars;
  final Map<EquityStage, PuzzleGrade> equityGrades;
  final Map<HiLoStage, int> hiLoStars;
  final Map<RangeStage, int> rangeStars;
  final int streak;
  final DateTime? lastDay;
}

abstract interface class CountingProgressRepository {
  Future<CountingProgress> load();
  Future<void> save(CountingProgress progress);
}

final class MemoryCountingProgressRepository
    implements CountingProgressRepository {
  MemoryCountingProgressRepository({CountingProgress? initial})
    : _progress = initial ?? CountingProgress();

  CountingProgress _progress;

  @override
  Future<CountingProgress> load() async => _progress;

  @override
  Future<void> save(CountingProgress progress) async => _progress = progress;
}

final class LocalCountingProgressRepository
    implements CountingProgressRepository {
  LocalCountingProgressRepository(this._preferences);

  final SharedPreferencesAsync _preferences;
  static const _key = 'chapter1.progress.v1';

  @override
  Future<CountingProgress> load() async {
    final saved = await _preferences.getString(_key);
    if (saved == null) return CountingProgress();
    final data = jsonDecode(saved) as Map<String, dynamic>;
    final stars = data['stars'] as Map<String, dynamic>;
    final grades = data['equityGrades'] as Map<String, dynamic>? ?? const {};
    final hiLoStars = data['hiLoStars'] as Map<String, dynamic>? ?? const {};
    final rangeStars = data['rangeStars'] as Map<String, dynamic>? ?? const {};
    DateTime? parseDate(String key) =>
        data[key] == null ? null : DateTime.parse(data[key] as String);
    return CountingProgress(
      energy: EnergyState(
        hearts: data['hearts'] as int,
        refillsAt: parseDate('refillsAt'),
      ),
      stars: {
        for (final stage in CountingStage.values)
          if (stars.containsKey(stage.name)) stage: stars[stage.name] as int,
      },
      equityGrades: {
        for (final stage in EquityStage.values)
          if (grades.containsKey(stage.name))
            stage: PuzzleGrade.values.byName(grades[stage.name] as String),
      },
      hiLoStars: {
        for (final stage in HiLoStage.values)
          if (hiLoStars.containsKey(stage.name))
            stage: hiLoStars[stage.name] as int,
      },
      rangeStars: {
        for (final stage in RangeStage.values)
          if (rangeStars.containsKey(stage.name))
            stage: rangeStars[stage.name] as int,
      },
      streak: data['streak'] as int,
      lastDay: parseDate('lastDay'),
    );
  }

  @override
  Future<void> save(CountingProgress progress) => _preferences.setString(
    _key,
    jsonEncode({
      'hearts': progress.energy.hearts,
      'refillsAt': progress.energy.refillsAt?.toUtc().toIso8601String(),
      'stars': {
        for (final entry in progress.stars.entries) entry.key.name: entry.value,
      },
      'equityGrades': {
        for (final entry in progress.equityGrades.entries)
          entry.key.name: entry.value.name,
      },
      'hiLoStars': {
        for (final entry in progress.hiLoStars.entries)
          entry.key.name: entry.value,
      },
      'rangeStars': {
        for (final entry in progress.rangeStars.entries)
          entry.key.name: entry.value,
      },
      'streak': progress.streak,
      'lastDay': progress.lastDay?.toIso8601String(),
    }),
  );
}

final class CountingProgressController extends ChangeNotifier {
  CountingProgressController(this.repository, {Clock? clock})
    : clock = clock ?? DateTime.now;

  final CountingProgressRepository repository;
  final Clock clock;
  CountingProgress _progress = CountingProgress();
  EnergyMeter? _meter;
  Future<void> _saveQueue = Future.value();
  bool _disposed = false;
  bool loading = true;
  bool loadFailed = false;
  bool saveFailed = false;

  EnergyState get energy => _meter?.state ?? _progress.energy;
  int starsFor(CountingStage stage) => _progress.stars[stage] ?? 0;
  CountingStage? get nextStage =>
      CountingStage.values.where((stage) => starsFor(stage) < 2).firstOrNull;
  bool isUnlocked(CountingStage stage) =>
      stage.index == 0 || starsFor(CountingStage.values[stage.index - 1]) >= 2;
  bool get equityUnlocked => nextStage == null;
  PuzzleGrade? equityGrade(EquityStage stage) => _progress.equityGrades[stage];
  EquityStage? get nextEquityStage => equityUnlocked
      ? EquityStage.values
            .where((stage) => (equityGrade(stage)?.stars ?? 0) < 2)
            .firstOrNull
      : null;
  bool isEquityUnlocked(EquityStage stage) =>
      equityUnlocked &&
      (stage.index == 0 ||
          (equityGrade(EquityStage.values[stage.index - 1])?.stars ?? 0) >= 2);
  bool get hiLoUnlocked => equityUnlocked && nextEquityStage == null;
  int hiLoStarsFor(HiLoStage stage) => _progress.hiLoStars[stage] ?? 0;
  bool isHiLoUnlocked(HiLoStage stage) =>
      hiLoUnlocked &&
      (stage.index == 0 ||
          hiLoStarsFor(HiLoStage.values[stage.index - 1]) >= 2);
  bool get rangesUnlocked => equityUnlocked && nextEquityStage == null;
  int rangeStarsFor(RangeStage stage) => _progress.rangeStars[stage] ?? 0;
  bool isRangeUnlocked(RangeStage stage) =>
      rangesUnlocked &&
      (stage.index == 0 ||
          rangeStarsFor(RangeStage.values[stage.index - 1]) >= 2);

  int get streak {
    final lastDay = _progress.lastDay;
    return lastDay != null && _today.difference(lastDay).inDays <= 1
        ? _progress.streak
        : 0;
  }

  DateTime get _today {
    final now = clock().toUtc();
    return DateTime.utc(now.year, now.month, now.day);
  }

  Future<void> load() async {
    loading = true;
    loadFailed = false;
    _notify();
    try {
      final progress = await repository.load();
      _meter = EnergyMeter(initial: progress.energy, clock: clock);
      _progress = progress;
    } on Exception {
      loadFailed = true;
    } on Error {
      loadFailed = true;
    } finally {
      loading = false;
      _notify();
    }
  }

  void spendHeart() {
    if (!_meter!.spendHeart()) return;
    _update(
      stars: _progress.stars,
      equityGrades: _progress.equityGrades,
      day: _progress.lastDay,
      streak: _progress.streak,
    );
  }

  void recordResult(CountingStage stage, CountingResult result) {
    _recordLesson(
      stars: {
        ..._progress.stars,
        if (result.stars > starsFor(stage)) stage: result.stars,
      },
      equityGrades: _progress.equityGrades,
    );
  }

  void recordEquityResult(EquityStage stage, PuzzleGrade grade) {
    _recordLesson(
      stars: _progress.stars,
      equityGrades: {
        ..._progress.equityGrades,
        if (grade.index > (equityGrade(stage)?.index ?? -1)) stage: grade,
      },
    );
  }

  void recordHiLoResult(HiLoStage stage, int stars) {
    _recordLesson(
      stars: _progress.stars,
      equityGrades: _progress.equityGrades,
      hiLoStars: {
        ..._progress.hiLoStars,
        if (stars > hiLoStarsFor(stage)) stage: stars,
      },
    );
  }

  void recordRangeResult(RangeStage stage, int stars) {
    if (stars < 2) _meter!.spendHeart();
    _recordLesson(
      stars: _progress.stars,
      equityGrades: _progress.equityGrades,
      rangeStars: {
        ..._progress.rangeStars,
        if (stars > rangeStarsFor(stage)) stage: stars,
      },
    );
  }

  void _recordLesson({
    required Map<CountingStage, int> stars,
    required Map<EquityStage, PuzzleGrade> equityGrades,
    Map<HiLoStage, int>? hiLoStars,
    Map<RangeStage, int>? rangeStars,
  }) {
    final today = _today;
    final last = _progress.lastDay;
    final day = last != null && last.isAfter(today) ? last : today;
    final streak = last == day
        ? _progress.streak
        : today.difference(last ?? today).inDays == 1
        ? _progress.streak + 1
        : 1;
    _update(
      stars: stars,
      equityGrades: equityGrades,
      hiLoStars: hiLoStars,
      rangeStars: rangeStars,
      day: day,
      streak: streak,
    );
  }

  void retrySave() => _persist(_progress);

  void _update({
    required Map<CountingStage, int> stars,
    required Map<EquityStage, PuzzleGrade> equityGrades,
    Map<HiLoStage, int>? hiLoStars,
    Map<RangeStage, int>? rangeStars,
    required DateTime? day,
    required int streak,
  }) {
    _progress = CountingProgress(
      energy: energy,
      stars: stars,
      equityGrades: equityGrades,
      hiLoStars: hiLoStars ?? _progress.hiLoStars,
      rangeStars: rangeStars ?? _progress.rangeStars,
      lastDay: day,
      streak: streak,
    );
    _notify();
    _persist(_progress);
  }

  void _persist(CountingProgress progress) {
    _saveQueue = _saveQueue.then((_) async {
      try {
        await repository.save(progress);
        if (saveFailed) {
          saveFailed = false;
          _notify();
        }
      } on Exception {
        saveFailed = true;
        _notify();
      }
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
