import 'dart:async';
import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import '../features/counting/counting_progress.dart';
import 'training_cloud.dart';

final class SyncedProgressRepository implements CountingProgressRepository {
  SyncedProgressRepository(this._local, this._cloud);

  final CountingProgressRepository _local;
  final ProgressCloud _cloud;
  static const _timeout = Duration(seconds: 3);
  Map<String, int> _pending = {};
  bool _syncing = false;

  Map<String, int> _scores(CountingProgress progress) => {
    for (final entry in progress.stars.entries)
      'counting.${entry.key.name}': entry.value,
    for (final entry in progress.equityGrades.entries)
      'equity.${entry.key.name}': entry.value.index,
    for (final entry in progress.hiLoStars.entries)
      'hilo.${entry.key.name}': entry.value,
    for (final entry in progress.rangeStars.entries)
      'range.${entry.key.name}': entry.value,
  };

  CountingProgress _merge(CountingProgress local, Map<String, int> scores) =>
      CountingProgress(
        energy: local.energy,
        streak: local.streak,
        lastDay: local.lastDay,
        stars: {
          for (final stage in CountingStage.values)
            stage: ?scores['counting.${stage.name}'],
        },
        equityGrades: {
          for (final stage in EquityStage.values)
            if (scores['equity.${stage.name}'] case final score?)
              stage: PuzzleGrade.values[score],
        },
        hiLoStars: {
          for (final stage in HiLoStage.values)
            stage: ?scores['hilo.${stage.name}'],
        },
        rangeStars: {
          for (final stage in RangeStage.values)
            stage: ?scores['range.${stage.name}'],
        },
      );

  @override
  Future<CountingProgress> load() async {
    final local = await _local.load();
    final scores = _scores(local);
    Map<String, int> online;
    try {
      online = await _cloud.stages().timeout(_timeout);
    } on Exception {
      return local;
    }
    for (final entry in online.entries) {
      scores.update(
        entry.key,
        (value) => max(value, entry.value),
        ifAbsent: () => entry.value,
      );
    }
    final merged = _merge(local, scores);
    await _local.save(merged);
    _queue({
      for (final entry in scores.entries)
        if (entry.value > (online[entry.key] ?? -1)) entry.key: entry.value,
    });
    return merged;
  }

  @override
  Future<void> save(CountingProgress progress) async {
    await _local.save(progress);
    _queue(_scores(progress));
  }

  void _queue(Map<String, int> scores) {
    _pending.addAll(scores);
    if (!_syncing && _pending.isNotEmpty) unawaited(_sync());
  }

  Future<void> _sync() async {
    _syncing = true;
    try {
      while (_pending.isNotEmpty) {
        final scores = _pending;
        _pending = {};
        try {
          await _cloud.saveStages(scores).timeout(_timeout);
        } on Exception {
          _pending = {...scores, ..._pending};
          return;
        }
      }
    } finally {
      _syncing = false;
    }
  }
}
