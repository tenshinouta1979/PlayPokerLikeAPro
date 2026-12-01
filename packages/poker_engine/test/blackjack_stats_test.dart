import 'dart:convert';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('pulse groups, median, fast percentage and count-only streak', () {
    final m = BlackjackMetrics();
    m.pulse(BlackjackPulseKind.tensLeft, true, const Duration(seconds: 2));
    m.pulse(BlackjackPulseKind.bustChance, false, const Duration(seconds: 4));
    m.pulse(BlackjackPulseKind.acesPlayed, true, const Duration(seconds: 6));
    m.pulse(BlackjackPulseKind.betSize, true, const Duration(seconds: 8));
    m.decision(BlackjackSkill.basic, true);
    m.decision(BlackjackSkill.deviation, false);
    expect(m.bestStreak, 2);
    expect(m.medianMillis, 5000);
    expect(m.fastPercent, 50);
    expect(m.accuracy(BlackjackSkill.tens), 100);
    expect(m.accuracy(BlackjackSkill.ramp), isNull);
    expect(m.accuracy(BlackjackSkill.deviation), 0);
    expect(m.weakest, BlackjackSkill.odds);
  });

  test('UTC daily claim, scoring, consecutive days and bounded history', () {
    final records = BlackjackRecords();
    final first = BlackjackDaily(DateTime.parse('2025-12-31T21:00:00-05:00'));
    final second = BlackjackDaily(DateTime.utc(2026, 1, 2));
    expect(first.key, '2026-01-01');
    expect(first.seed, 20260101);
    for (final day in [first, second]) {
      expect(records.claim(day.key), true);
      expect(records.claim(day.key), false);
      final metrics = BlackjackMetrics()..hands = BlackjackDaily.hands;
      metrics.pulse(
          BlackjackPulseKind.trueCount, true, const Duration(seconds: 6));
      expect(day.score(metrics, 10000), 215);
      records.add(BlackjackSessionResult(
          day.key, BlackjackActivity.daily, day.day, metrics,
          dailyKey: day.key, dailyScore: day.score(metrics, 10000)));
    }
    for (var i = 0; i < 25; i++) {
      records.add(BlackjackSessionResult('run-$i', BlackjackActivity.run,
          second.day, BlackjackMetrics()..hands = 3,
          runScore: i));
    }
    final restored = BlackjackRecords.fromJson(
        jsonDecode(jsonEncode(records.toJson())) as Map<String, dynamic>);
    expect(restored.recent.length, 20);
    expect(restored.dailyLeaders.length, 2);
    expect(restored.streakLeaders.first.metrics.bestStreak, 1);
    expect(restored.dailyStreak(second), 2);
    expect(restored.dailyStreak(BlackjackDaily(DateTime.utc(2026, 1, 4))), 0);
    expect(restored.bestRun, 24);
    expect(restored.lifetime.hands, 83);
    expect(restored.lifetime.medianMillis, 6000);
  });
}
