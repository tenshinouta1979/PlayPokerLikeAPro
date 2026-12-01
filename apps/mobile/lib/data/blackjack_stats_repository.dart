import 'dart:convert';

import 'package:poker_engine/poker_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class BlackjackStatsRepository {
  BlackjackRecords get records;
  Future<bool> claimDaily(String day);
  Future<void> record(BlackjackSessionResult result);
}

final class LocalBlackjackStatsRepository implements BlackjackStatsRepository {
  LocalBlackjackStatsRepository(this._preferences);

  static const _key = 'blackjack.stats.v1';
  final SharedPreferencesAsync _preferences;
  Future<void> _writes = Future.value();
  @override
  BlackjackRecords records = BlackjackRecords();

  Future<void> load() async {
    try {
      final json = await _preferences.getString(_key);
      if (json != null) {
        records = BlackjackRecords.fromJson(
          jsonDecode(json) as Map<String, dynamic>,
        );
      }
    } on Exception {
      records = BlackjackRecords();
    } on TypeError {
      records = BlackjackRecords();
    }
  }

  @override
  Future<bool> claimDaily(String day) async {
    if (!records.claim(day)) return false;
    await _save();
    return true;
  }

  @override
  Future<void> record(BlackjackSessionResult result) {
    records.add(result);
    return _save();
  }

  Future<void> _save() {
    final data = jsonEncode(records.toJson());
    return _writes = _writes
        .then((_) => _preferences.setString(_key, data))
        .then<void>((_) {}, onError: (Object _) {});
  }
}
