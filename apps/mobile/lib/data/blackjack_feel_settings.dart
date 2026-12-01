import 'package:shared_preferences/shared_preferences.dart';

import '../features/blackjack/blackjack_feedback.dart';

final class BlackjackFeelSettings {
  BlackjackFeelSettings(this._preferences);

  static const _key = 'blackjack.feel.v1';
  final SharedPreferencesAsync _preferences;
  Future<void> _writes = Future.value();

  Future<BlackjackFeel> load() async {
    await _writes;
    final flags = await _preferences.getInt(_key);
    if (flags == null) return defaultBlackjackFeel;
    return (sound: flags & 1 != 0, haptics: flags & 2 != 0);
  }

  Future<void> save(BlackjackFeel feel) {
    final flags = (feel.sound ? 1 : 0) | (feel.haptics ? 2 : 0);
    final next = _writes.then((_) => _preferences.setInt(_key, flags));
    _writes = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }
}
