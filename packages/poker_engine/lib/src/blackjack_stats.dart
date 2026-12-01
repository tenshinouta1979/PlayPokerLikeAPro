import 'dart:math';

import 'blackjack_pulse.dart';

enum BlackjackActivity { rookie, casino, sharp, bankroll, run, daily }

enum BlackjackSkill {
  aces,
  tens,
  running,
  trueCount,
  odds,
  sizing,
  ramp,
  basic,
  deviation
}

BlackjackSkill blackjackPulseSkill(BlackjackPulseKind kind) => switch (kind) {
      BlackjackPulseKind.acesPlayed => BlackjackSkill.aces,
      BlackjackPulseKind.tensPlayed ||
      BlackjackPulseKind.tensLeft =>
        BlackjackSkill.tens,
      BlackjackPulseKind.running => BlackjackSkill.running,
      BlackjackPulseKind.trueCount => BlackjackSkill.trueCount,
      BlackjackPulseKind.bustChance ||
      BlackjackPulseKind.tenChance =>
        BlackjackSkill.odds,
      BlackjackPulseKind.betSize => BlackjackSkill.sizing,
    };

final class BlackjackMetrics {
  final _skills = <BlackjackSkill, (int, int)>{};
  final _timings = <int, int>{};
  int hands = 0, net = 0, bestStreak = 0;
  int _streak = 0, _answers = 0, _fast = 0;

  int attempts(BlackjackSkill skill) => _skills[skill]?.$2 ?? 0;
  int? accuracy(BlackjackSkill skill) => switch (_skills[skill]) {
        (final correct, final total) => (100 * correct / total).round(),
        null => null,
      };
  int? get fastPercent =>
      _answers == 0 ? null : (100 * _fast / _answers).round();
  int? get medianMillis {
    if (_answers == 0) return null;
    final times = _timings.keys.toList()..sort();
    final first = (_answers - 1) ~/ 2, second = _answers ~/ 2;
    int? lower;
    var seen = 0;
    for (final ms in times) {
      seen += _timings[ms]!;
      if (seen > first) lower ??= ms;
      if (seen > second) return ((lower! + ms) / 2).round();
    }
    return null;
  }

  BlackjackSkill? get weakest {
    BlackjackSkill? result;
    var lowest = 100;
    for (final skill in BlackjackSkill.values) {
      final pct = accuracy(skill);
      if (pct != null && pct < lowest) {
        result = skill;
        lowest = pct;
      }
    }
    return result;
  }

  void decision(BlackjackSkill skill, bool correct) {
    final (hits, total) = _skills[skill] ?? (0, 0);
    _skills[skill] = (hits + (correct ? 1 : 0), total + 1);
  }

  void pulse(BlackjackPulseKind kind, bool correct, Duration elapsed,
      {bool forgiven = false}) {
    final skill = blackjackPulseSkill(kind);
    decision(skill, correct);
    final ms = elapsed.inMilliseconds;
    _answers++;
    if (correct && elapsed <= blackjackFastAnswer) _fast++;
    _timings.update(ms, (n) => n + 1, ifAbsent: () => 1);
    if (skill.index <= BlackjackSkill.trueCount.index) {
      if (correct) {
        bestStreak = max(bestStreak, ++_streak);
      } else if (!forgiven) {
        _streak = 0;
      }
    }
  }

  void merge(BlackjackMetrics other) {
    for (final entry in other._skills.entries) {
      final (hits, total) = _skills[entry.key] ?? (0, 0);
      _skills[entry.key] = (hits + entry.value.$1, total + entry.value.$2);
    }
    for (final entry in other._timings.entries) {
      _timings.update(entry.key, (n) => n + entry.value,
          ifAbsent: () => entry.value);
    }
    hands += other.hands;
    net += other.net;
    bestStreak = max(bestStreak, other.bestStreak);
    _answers += other._answers;
    _fast += other._fast;
  }

  Map<String, Object?> toJson() => {
        'hands': hands,
        'net': net,
        'best': bestStreak,
        'streak': _streak,
        'answers': _answers,
        'fast': _fast,
        'skills': {
          for (final e in _skills.entries) e.key.name: [e.value.$1, e.value.$2]
        },
        'times': {for (final e in _timings.entries) '${e.key}': e.value},
      };

  factory BlackjackMetrics.fromJson(Map<String, dynamic> json) {
    final metrics = BlackjackMetrics()
      ..hands = json['hands'] as int
      ..net = json['net'] as int
      ..bestStreak = json['best'] as int
      .._streak = json['streak'] as int
      .._answers = json['answers'] as int
      .._fast = json['fast'] as int;
    for (final e in (json['skills'] as Map<String, dynamic>).entries) {
      final pair = e.value as List;
      metrics._skills[BlackjackSkill.values.byName(e.key)] =
          (pair[0] as int, pair[1] as int);
    }
    for (final e in (json['times'] as Map<String, dynamic>).entries) {
      metrics._timings[int.parse(e.key)] = e.value as int;
    }
    return metrics;
  }

  BlackjackMetrics();
}

final class BlackjackDaily {
  BlackjackDaily(DateTime time)
      : day = DateTime.utc(
            time.toUtc().year, time.toUtc().month, time.toUtc().day);

  static const hands = 4;
  final DateTime day;
  String get key => day.toIso8601String().split('T').first;
  int get seed => day.year * 10000 + day.month * 100 + day.day;

  int score(BlackjackMetrics metrics, int chips) => max(
      0,
      chips ~/ 100 +
          (metrics.accuracy(BlackjackSkill.running) ?? 0) +
          (metrics.accuracy(BlackjackSkill.trueCount) ?? 0) +
          (metrics.accuracy(BlackjackSkill.ramp) ?? 0) +
          15 * metrics.bestStreak);
}

final class BlackjackSessionResult {
  BlackjackSessionResult(
      this.id, this.activity, this.finished, BlackjackMetrics metrics,
      {this.dailyKey, this.dailyScore, this.runScore})
      : metrics = BlackjackMetrics.fromJson(metrics.toJson());

  final String id;
  final BlackjackActivity activity;
  final DateTime finished;
  final BlackjackMetrics metrics;
  final String? dailyKey;
  final int? dailyScore, runScore;

  Map<String, Object?> toJson() => {
        'id': id,
        'activity': activity.name,
        'finished': finished.toIso8601String(),
        'metrics': metrics.toJson(),
        'day': dailyKey,
        'dailyScore': dailyScore,
        'runScore': runScore,
      };

  factory BlackjackSessionResult.fromJson(Map<String, dynamic> json) =>
      BlackjackSessionResult(
        json['id'] as String,
        BlackjackActivity.values.byName(json['activity'] as String),
        DateTime.parse(json['finished'] as String),
        BlackjackMetrics.fromJson(json['metrics'] as Map<String, dynamic>),
        dailyKey: json['day'] as String?,
        dailyScore: json['dailyScore'] as int?,
        runScore: json['runScore'] as int?,
      );
}

final class BlackjackRecords {
  final lifetime = BlackjackMetrics();
  final recent = <BlackjackSessionResult>[];
  final streakLeaders = <BlackjackSessionResult>[];
  final dailyLeaders = <BlackjackSessionResult>[];
  final _dailyAttempts = <String, bool>{};
  String? _lastRunId;
  int bestRun = 0;

  bool attempted(String day) => _dailyAttempts.containsKey(day);
  bool played(String day) => _dailyAttempts[day] ?? false;
  bool claim(String day) {
    if (attempted(day)) return false;
    _dailyAttempts[day] = false;
    return true;
  }

  int dailyStreak(BlackjackDaily today) {
    var day = today.day;
    if (!played(today.key)) day = day.subtract(const Duration(days: 1));
    var streak = 0;
    while (played(BlackjackDaily(day).key)) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  void add(BlackjackSessionResult result) {
    if (_lastRunId == result.id ||
        recent.any((previous) => previous.id == result.id)) return;
    if (result.activity == BlackjackActivity.run) _lastRunId = result.id;
    lifetime.merge(result.metrics);
    recent.insert(0, result);
    if (recent.length > 20) recent.removeLast();
    if (result.metrics.bestStreak > 0) {
      _rank(streakLeaders, result, (r) => r.metrics.bestStreak);
    }
    if (result.dailyKey case final key?) {
      if (result.dailyScore != null && attempted(key) && !played(key)) {
        _dailyAttempts[key] = true;
        _rank(dailyLeaders, result, (r) => r.dailyScore!);
      }
    }
    bestRun = max(bestRun, result.runScore ?? 0);
  }

  void _rank(List<BlackjackSessionResult> list, BlackjackSessionResult result,
      int Function(BlackjackSessionResult) score) {
    list.add(result);
    list.sort((a, b) {
      final points = score(b).compareTo(score(a));
      return points == 0 ? a.finished.compareTo(b.finished) : points;
    });
    if (list.length > 5) list.removeLast();
  }

  Map<String, Object?> toJson() => {
        'lifetime': lifetime.toJson(),
        'recent': recent.map((r) => r.toJson()).toList(),
        'streaks': streakLeaders.map((r) => r.toJson()).toList(),
        'daily': dailyLeaders.map((r) => r.toJson()).toList(),
        'days': _dailyAttempts,
        'bestRun': bestRun,
        'lastRun': _lastRunId,
      };

  factory BlackjackRecords.fromJson(Map<String, dynamic> json) {
    Iterable<BlackjackSessionResult> results(String key) =>
        (json[key] as List).map((item) =>
            BlackjackSessionResult.fromJson(item as Map<String, dynamic>));
    return BlackjackRecords()
      ..lifetime.merge(
          BlackjackMetrics.fromJson(json['lifetime'] as Map<String, dynamic>))
      ..recent.addAll(results('recent'))
      ..streakLeaders.addAll(results('streaks'))
      ..dailyLeaders.addAll(results('daily'))
      .._dailyAttempts.addAll(Map<String, bool>.from(json['days'] as Map))
      ..bestRun = json['bestRun'] as int
      .._lastRunId = json['lastRun'] as String?;
  }

  BlackjackRecords();
}
