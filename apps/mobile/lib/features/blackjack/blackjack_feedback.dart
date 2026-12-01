import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum BlackjackCue {
  deal,
  flip,
  discard,
  bet,
  payout,
  win,
  blackjack,
  bust,
  lose,
  push,
  pulseOpen,
  correct,
  wrong,
  streakUp,
  reshuffle,
}

enum BlackjackBuzz { light, medium, heavy, selection }

typedef BlackjackFeel = ({bool sound, bool haptics});

const defaultBlackjackFeel = (sound: true, haptics: true);

abstract interface class BlackjackFeedback {
  void activate();
  void play(BlackjackCue cue);
  void vibrate(BlackjackBuzz buzz);
  void silence();
}

final class DeviceBlackjackFeedback implements BlackjackFeedback {
  bool _activated = !kIsWeb;
  int _generation = 0;
  final _pools = <BlackjackCue, Future<AudioPool>>{};
  final _playing = <StopFunction, Timer>{};

  @override
  void activate() => _activated = true;

  @override
  void play(BlackjackCue cue) {
    if (_activated) unawaited(_play(cue, _generation));
  }

  Future<void> _play(BlackjackCue cue, int generation) async {
    try {
      final pool = await _pools.putIfAbsent(
        cue,
        () => AudioPool.createFromAsset(
          path: 'sfx/${cue.name}.wav',
          maxPlayers: 2,
          playerMode: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
              ? PlayerMode.lowLatency
              : PlayerMode.mediaPlayer,
        ),
      );
      if (generation != _generation) return;
      final stop = await pool.start(volume: .35);
      if (generation != _generation) {
        await stop();
        return;
      }
      // Android SoundPool does not emit a completion event in low-latency mode.
      _playing[stop] = Timer(const Duration(milliseconds: 650), () {
        _playing.remove(stop);
        unawaited(_stop(stop));
      });
    } catch (_) {
      // Audio is optional: missing output or a browser policy cannot block play.
    }
  }

  Future<void> _stop(StopFunction stop) async {
    try {
      await stop();
    } catch (_) {}
  }

  @override
  void silence() {
    _generation++;
    for (final entry in _playing.entries) {
      entry.value.cancel();
      unawaited(_stop(entry.key));
    }
    _playing.clear();
  }

  @override
  void vibrate(BlackjackBuzz buzz) {
    if (kIsWeb) return;
    unawaited(switch (buzz) {
      BlackjackBuzz.light => HapticFeedback.lightImpact(),
      BlackjackBuzz.medium => HapticFeedback.mediumImpact(),
      BlackjackBuzz.heavy => HapticFeedback.heavyImpact(),
      BlackjackBuzz.selection => HapticFeedback.selectionClick(),
    });
  }
}
