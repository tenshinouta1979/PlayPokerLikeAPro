import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class PokerBeginnerProgress {
  PokerBeginnerProgress([this._preferences]);

  static const _key = 'poker.beginner.decisions.v1';
  final SharedPreferencesAsync? _preferences;
  final _grades = <BeginnerGrade>[];
  Future<void> _writes = Future.value();

  int get count => _grades.length;
  int get percent => PokerBeginner.accuracy(_grades);

  Future<void> load() async {
    await _writes;
    final saved = await _preferences?.getStringList(_key);
    if (saved == null) return;
    final byName = {
      for (final grade in BeginnerGrade.values) grade.name: grade,
    };
    _grades
      ..clear()
      ..addAll(saved.map((value) => byName[value]).whereType<BeginnerGrade>());
    if (_grades.length > PokerBeginner.window) {
      _grades.removeRange(0, _grades.length - PokerBeginner.window);
    }
  }

  Future<void> record(BeginnerGrade grade) {
    _grades.add(grade);
    if (_grades.length > PokerBeginner.window) _grades.removeAt(0);
    final preferences = _preferences;
    if (preferences == null) return Future.value();
    final snapshot = [for (final grade in _grades) grade.name];
    final next = _writes.then((_) => preferences.setStringList(_key, snapshot));
    _writes = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }
}
