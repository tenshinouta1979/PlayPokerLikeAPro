import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/data/poker_beginner_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Preferences implements SharedPreferencesAsync {
  final _values = <String, List<String>>{};

  @override
  Future<List<String>?> getStringList(String key) async => _values[key];

  @override
  Future<void> setStringList(String key, List<String> value) async {
    _values[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('restores the latest 100 decisions in write order', () async {
    final preferences = _Preferences();
    final progress = PokerBeginnerProgress(preferences);
    await Future.wait([
      for (var i = 0; i < 12; i++) progress.record(BeginnerGrade.mistake),
      for (var i = 0; i < 45; i++) progress.record(BeginnerGrade.good),
      for (var i = 0; i < 25; i++) progress.record(BeginnerGrade.okay),
      for (var i = 0; i < 30; i++) progress.record(BeginnerGrade.mistake),
    ]);
    final restored = PokerBeginnerProgress(preferences);
    await restored.load();
    expect(restored.count, PokerBeginner.window);
    expect(restored.percent, PokerBeginner.target);
  });
}
