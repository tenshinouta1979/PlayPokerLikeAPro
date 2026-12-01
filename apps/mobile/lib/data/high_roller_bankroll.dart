import 'package:shared_preferences/shared_preferences.dart';

final class HighRollerBankroll {
  HighRollerBankroll(this._preferences);

  static const _key = 'blackjack.highRoller.bankroll.v1';
  final SharedPreferencesAsync _preferences;
  Future<void> _writes = Future.value();

  Future<int?> load() async {
    await _writes;
    final saved = await _preferences.getInt(_key);
    return saved != null && saved >= 0 ? saved : null;
  }

  Future<void> save(int cents) {
    final next = _writes.then((_) => _preferences.setInt(_key, cents));
    _writes = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }
}
