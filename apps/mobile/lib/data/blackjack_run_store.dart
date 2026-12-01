import 'dart:convert';

import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class BlackjackRunStore {
  BlackjackRunStore(this._preferences);

  static const _key = 'blackjack.run.v1';
  final SharedPreferencesAsync _preferences;
  Future<void> _writes = Future.value();
  BlackjackRun? run;
  int best = 0;

  Future<void> load() async {
    try {
      final raw = await _preferences.getString(_key);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      best = data['best'] as int;
      if (data['run'] case final Map<String, dynamic> active) {
        run = BlackjackRun.fromJson(active);
      }
    } on Exception {
      run = null;
    } on TypeError {
      run = null;
    }
  }

  Future<void> save() {
    final active = run;
    if (active != null &&
        active.ended &&
        !active.short &&
        active.score > best) {
      best = active.score;
    }
    final data = jsonEncode({'run': active?.toJson(), 'best': best});
    return _writes = _writes
        .then((_) => _preferences.setString(_key, data))
        .then<void>((_) {}, onError: (Object _) {});
  }
}
