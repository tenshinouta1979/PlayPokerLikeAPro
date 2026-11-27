typedef Clock = DateTime Function();

final class EnergyState {
  const EnergyState({
    this.hearts = EnergyMeter.maximum,
    this.refillsAt,
  });

  final int hearts;
  final DateTime? refillsAt;
}

final class EnergyMeter {
  EnergyMeter({
    EnergyState initial = const EnergyState(),
    Clock? clock,
  })  : _state = initial,
        _clock = clock ?? DateTime.now {
    RangeError.checkValueInInterval(initial.hearts, 0, maximum, 'hearts');
    if ((initial.hearts == maximum) != (initial.refillsAt == null)) {
      throw ArgumentError('Only full energy has no scheduled refill.');
    }
  }

  static const maximum = 5;
  static const refillInterval = Duration(minutes: 30);

  final Clock _clock;
  EnergyState _state;

  EnergyState get state => _refresh(_clock());

  bool spendHeart() {
    final now = _clock();
    final current = _refresh(now);
    if (current.hearts == 0) return false;
    _state = EnergyState(
      hearts: current.hearts - 1,
      refillsAt: current.refillsAt ?? now.add(refillInterval),
    );
    return true;
  }

  EnergyState _refresh(DateTime now) {
    var hearts = _state.hearts;
    var deadline = _state.refillsAt;
    while (deadline != null && !now.isBefore(deadline)) {
      hearts++;
      deadline = hearts == maximum ? null : deadline.add(refillInterval);
    }
    if (hearts != _state.hearts) {
      _state = EnergyState(hearts: hearts, refillsAt: deadline);
    }
    return _state;
  }
}
