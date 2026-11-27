import 'dart:math';

import 'cards.dart';
import 'hand_evaluator.dart';

enum BettingStreet { preflop, flop, turn, river, complete }

enum ActionType { fold, check, call, bet, raise }

final class PlayerAction {
  const PlayerAction.fold()
      : type = ActionType.fold,
        amount = null;
  const PlayerAction.check()
      : type = ActionType.check,
        amount = null;
  const PlayerAction.call()
      : type = ActionType.call,
        amount = null;
  const PlayerAction.bet(int to)
      : type = ActionType.bet,
        amount = to;
  const PlayerAction.raiseTo(int to)
      : type = ActionType.raise,
        amount = to;

  final ActionType type;

  /// Target total commitment on the current street, not the amount to add.
  final int? amount;
}

final class LegalActions {
  const LegalActions._(this.toCall, this.aggression, this.minTo, this.maxTo);
  final int toCall;
  bool get canCheck => toCall == 0;
  final ActionType? aggression;
  final int? minTo;
  final int? maxTo;
}

final class SeatView {
  SeatView._(_Seat seat, {required bool visible})
      : stack = seat.stack,
        contribution = seat.contribution,
        streetContribution = seat.streetContribution,
        folded = seat.folded,
        holeCards = List.unmodifiable(visible ? seat.cards : <Card>[]);
  final int stack;
  final int contribution;
  final int streetContribution;
  final bool folded;
  final List<Card> holeCards;
}

final class PotAward {
  PotAward._(this.amount, Map<int, int> shares, {this.isRefund = false})
      : shares = Map.unmodifiable(shares);
  final int amount;
  final Map<int, int> shares;
  final bool isRefund;
}

final class HandView {
  HandView._(HoldemHand hand, int? viewer)
      : street = hand._street,
        button = hand.button,
        bigBlind = hand.bigBlind,
        actor = hand._actor,
        pot = hand._street == BettingStreet.complete ? 0 : hand._pot,
        actions = hand._legalActions(),
        board = List.unmodifiable(hand._board),
        seats = List.unmodifiable([
          for (var i = 0; i < hand._seats.length; i++)
            SeatView._(hand._seats[i],
                visible:
                    viewer == i || (hand._showdown && !hand._seats[i].folded)),
        ]),
        awards = List.unmodifiable(hand._awards);

  final BettingStreet street;
  final int button;
  final int bigBlind;
  final int? actor;
  final int pot;
  final LegalActions? actions;
  final List<Card> board;
  final List<SeatView> seats;
  final List<PotAward> awards;
}

/// One no-limit Hold'em hand with occupied seats in clockwise order.
final class HoldemHand {
  HoldemHand({
    required List<int> stacks,
    required this.button,
    required this.smallBlind,
    required this.bigBlind,
    int? seed,
  }) : _deck = DeckManager(seed: seed) {
    RangeError.checkValueInInterval(stacks.length, 2, 9, 'stacks.length');
    RangeError.checkValidIndex(button, stacks, 'button');
    if (smallBlind < 1 || bigBlind < smallBlind || stacks.any((s) => s <= 0)) {
      throw ArgumentError('Expected positive stacks and valid blinds.');
    }
    _seats = [for (final stack in stacks) _Seat(stack)];
    final small = stacks.length == 2 ? button : _next(button);
    final big = _next(small);
    for (var round = 0; round < 2; round++) {
      for (var i = 1; i <= _seats.length; i++) {
        _seats[(button + i) % _seats.length].cards.add(_deck.deal());
      }
    }
    _pay(_seats[small], min(smallBlind, _seats[small].stack));
    _pay(_seats[big], min(bigBlind, _seats[big].stack));
    _currentBet = _lastFullRaise = bigBlind;
    _advance(big);
  }

  final int button;
  final int smallBlind;
  final int bigBlind;
  final DeckManager _deck;
  late final List<_Seat> _seats;
  final List<Card> _board = [];
  final List<PotAward> _awards = [];
  BettingStreet _street = BettingStreet.preflop;
  int? _actor;
  int _currentBet = 0, _lastFullRaise = 0;
  bool _showdown = false;

  HandView view({int? viewer}) {
    if (viewer != null) RangeError.checkValidIndex(viewer, _seats, 'viewer');
    return HandView._(this, viewer);
  }

  int get _pot => _seats.fold(0, (pot, seat) => pot + seat.contribution);
  int _next(int index) => (index + 1) % _seats.length;
  Iterable<_Seat> get _live => _seats.where((seat) => !seat.folded);
  Iterable<_Seat> get _withChips => _live.where((seat) => seat.stack > 0);

  void act(int seatIndex, PlayerAction action) {
    if (seatIndex != _actor) throw StateError('It is not this seat’s turn.');
    final legal = _legalActions()!;
    final seat = _seats[seatIndex];
    switch (action.type) {
      case ActionType.fold:
        seat.folded = true;
      case ActionType.check:
        if (!legal.canCheck) throw StateError('Cannot check facing a bet.');
        seat.actedAt = _currentBet;
      case ActionType.call:
        if (legal.canCheck) throw StateError('There is no bet to call.');
        _pay(seat, legal.toCall);
        seat.actedAt = _currentBet;
      case ActionType.bet:
      case ActionType.raise:
        final to = action.amount!;
        if (legal.aggression != action.type ||
            to < legal.minTo! ||
            to > legal.maxTo!) {
          throw StateError('Bet or raise is not legal.');
        }
        final increment = to - _currentBet;
        if (increment >= _lastFullRaise) _lastFullRaise = increment;
        _currentBet = to;
        _pay(seat, to - seat.streetContribution);
        seat.actedAt = to;
    }
    _advance(seatIndex);
  }

  LegalActions? _legalActions() {
    if (_actor == null) return null;
    final seat = _seats[_actor!];
    final toCall = min(seat.stack, _toCall(seat));
    final maxTo = seat.stack + seat.streetContribution;
    if (_withChips.length <= 1 ||
        maxTo <= _currentBet ||
        (seat.actedAt != null &&
            _currentBet - seat.actedAt! < _lastFullRaise)) {
      return LegalActions._(toCall, null, null, null);
    }
    final minTo = min(maxTo, _currentBet + _lastFullRaise);
    return LegalActions._(toCall,
        _currentBet == 0 ? ActionType.bet : ActionType.raise, minTo, maxTo);
  }

  int _toCall(_Seat seat) {
    final target = _withChips.length > 1
        ? _currentBet
        : _live.fold(
            0, (highest, other) => max(highest, other.streetContribution));
    return max(0, target - seat.streetContribution);
  }

  void _advance(int after) {
    _actor = null;
    if (_live.length == 1) {
      _settle();
      return;
    }
    final canBet = _withChips.length > 1;
    for (var i = 1; i <= _seats.length; i++) {
      final index = (after + i) % _seats.length;
      final seat = _seats[index];
      if (!seat.folded &&
          seat.stack > 0 &&
          (_toCall(seat) > 0 || (canBet && seat.actedAt == null))) {
        _actor = index;
        return;
      }
    }
    if (!canBet || _street == BettingStreet.river) {
      while (_board.length < 5) {
        _dealStreet();
      }
      _showdown = true;
      _settle();
      return;
    }
    _street = BettingStreet.values[_street.index + 1];
    _dealStreet();
    for (final seat in _seats) {
      seat.streetContribution = 0;
      seat.actedAt = null;
    }
    _currentBet = 0;
    _lastFullRaise = bigBlind;
    _advance(button);
  }

  void _dealStreet() {
    _deck.burn();
    final count = _board.isEmpty ? 3 : 1;
    for (var i = 0; i < count; i++) {
      _board.add(_deck.deal());
    }
  }

  void _pay(_Seat seat, int chips) {
    seat.stack -= chips;
    seat.contribution += chips;
    seat.streetContribution += chips;
  }

  void _settle() {
    _street = BettingStreet.complete;
    if (!_showdown) {
      final ordered = List.generate(_seats.length, (i) => i)
        ..sort(
            (a, b) => _seats[b].contribution.compareTo(_seats[a].contribution));
      final highest = ordered.first;
      final refund =
          _seats[highest].contribution - _seats[ordered[1]].contribution;
      _award(_pot - refund, [_seats.indexOf(_live.single)]);
      if (refund > 0) _award(refund, [highest], refund: true);
      return;
    }
    final ranks = <int, int>{
      for (var i = 0; i < _seats.length; i++)
        if (!_seats[i].folded) i: scoreDisjointHands(_seats[i].cards, _board),
    };
    final levels = _seats.map((seat) => seat.contribution).toSet().toList()
      ..sort();
    var previous = 0;
    for (final level in levels.where((level) => level > 0)) {
      final involved = [
        for (var i = 1; i <= _seats.length; i++)
          if (_seats[(button + i) % _seats.length].contribution >= level)
            (button + i) % _seats.length,
      ];
      final amount = (level - previous) * involved.length;
      previous = level;
      if (involved.length == 1) {
        _award(amount, involved, refund: true);
        continue;
      }
      final eligible = involved.where((i) => !_seats[i].folded).toList();
      final best = eligible.map((i) => ranks[i]!).reduce(max);
      _award(amount, eligible.where((i) => ranks[i] == best).toList());
    }
  }

  void _award(int amount, List<int> winners, {bool refund = false}) {
    final shares = <int, int>{};
    for (var i = 0; i < winners.length; i++) {
      final share =
          amount ~/ winners.length + (i < amount % winners.length ? 1 : 0);
      _seats[winners[i]].stack += share;
      shares[winners[i]] = share;
    }
    _awards.add(PotAward._(amount, shares, isRefund: refund));
  }
}

final class _Seat {
  _Seat(this.stack);
  int stack;
  int contribution = 0, streetContribution = 0;
  int? actedAt;
  bool folded = false;
  final List<Card> cards = [];
}
