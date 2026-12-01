import 'dart:math';

import 'bots.dart';
import 'cards.dart';
import 'holdem.dart';
import 'odds.dart';

enum TablePosition { button, smallBlind, bigBlind, underTheGun, hijack, cutoff }

final class TableSeat {
  const TableSeat._(this.stack, this.position, this.hand);

  final int stack;
  final TablePosition? position;
  final SeatView? hand;
  bool get sittingOut => hand == null;
}

final class TableAction {
  const TableAction._(this.street, this.seat, this.action, this.chipsAdded);

  final BettingStreet street;
  final int seat;
  final PlayerAction action;
  final int chipsAdded;
}

final class HeroReview {
  const HeroReview._(this.play, this.equity, this.feedback);

  final TableAction play;
  final double equity;
  final CoachFeedback feedback;
}

final class TableAward {
  TableAward._(PotAward award, List<int> seats)
      : amount = award.amount,
        isRefund = award.isRefund,
        shares = Map.unmodifiable({
          for (final entry in award.shares.entries)
            seats[entry.key]: entry.value,
        });

  final int amount;
  final bool isRefund;
  final Map<int, int> shares;
}

final class BotTableView {
  BotTableView._(BotTableSession session, HandView hand)
      : number = session._number,
        street = hand.street,
        actor = hand.actor == null ? null : session._active[hand.actor!],
        board = hand.board,
        pot = hand.pot,
        legal = hand.actions,
        actions = List.unmodifiable(session._actions),
        review = List.unmodifiable(session._review),
        awards = List.unmodifiable(
            hand.awards.map((award) => TableAward._(award, session._active))),
        seats = List.unmodifiable([
          for (var i = 0; i < BotTableSession.seatCount; i++)
            if (session._active.indexOf(i) case final index when index >= 0)
              TableSeat._(
                  hand.seats[index].stack,
                  _position(hand.button, index, session._active.length),
                  hand.seats[index])
            else
              TableSeat._(session._stacks[i], null, null),
        ]);

  final int number;
  final BettingStreet street;
  final int? actor;
  final List<Card> board;
  final int pot;
  final LegalActions? legal;
  final List<TableSeat> seats;
  final List<TableAward> awards;
  final List<TableAction> actions;
  final List<HeroReview> review;

  bool get complete => street == BettingStreet.complete;
  bool get heroTurn => actor == BotTableSession.hero;
  double? get potOdds =>
      heroTurn ? PokerOdds.potOdds(pot, legal!.toCall) : null;

  int targetForPotFraction(double fraction) {
    if (!heroTurn || legal?.aggression == null) {
      throw StateError('Hero cannot bet or raise.');
    }
    final paid = seats[BotTableSession.hero].hand!.streetContribution;
    final call = legal!.toCall;
    return (paid + call + ((pot + call) * fraction).round())
        .clamp(legal!.minTo!, legal!.maxTo!);
  }
}

TablePosition _position(int button, int seat, int count) {
  final distance = (seat - button) % count;
  if (count == 2 && distance == 1) return TablePosition.bigBlind;
  return switch (distance) {
    0 => TablePosition.button,
    1 => TablePosition.smallBlind,
    2 => TablePosition.bigBlind,
    _ => TablePosition.values[6 - count + distance],
  };
}

final class HeroAnalysis {
  const HeroAnalysis._(this.equity, this.improvementCards);

  final double equity;
  final int? improvementCards;
}

/// Snapshot of the acting seat only, suitable for sending to another isolate.
final class BotTableTurn {
  const BotTableTurn._(this._id, this._hand, this._style, this._seed);

  final int _id;
  final HandView _hand;
  final BotStyle? _style;
  final int _seed;
}

final class BotTableMove {
  const BotTableMove._(this._id, this.action);

  final int _id;
  final PlayerAction action;
}

BotTableMove decideBotTableTurn(BotTableTurn turn, {int iterations = 96}) =>
    BotTableMove._(
      turn._id,
      BotDecisionEngine(seed: turn._seed).decide(
        turn._hand,
        BotProfile.preset(turn._style!),
        equityIterations: iterations,
      ),
    );

HeroAnalysis analyzeBotTableHero(BotTableTurn turn, {int iterations = 360}) {
  if (turn._style != null) throw StateError('It is not the hero’s turn.');
  final hand = turn._hand;
  final cards = hand.seats[hand.actor!].holeCards;
  return HeroAnalysis._(
    EquityCalculator.monteCarlo(
      hero: cards,
      board: hand.board,
      unknownOpponents: hand.seats.where((seat) => !seat.folded).length - 1,
      iterations: iterations,
      seed: turn._seed,
    ).equity,
    hand.board.length == 3 || hand.board.length == 4
        ? OutsCalculator.calculate(hero: cards, board: hand.board).outs.length
        : null,
  );
}

/// Six fixed table seats. Busted players sit out until rebuys between hands.
final class BotTableSession {
  BotTableSession({int? seed, List<int>? stacks})
      : _random = Random(seed),
        _stacks = List.of(stacks ?? List.filled(seatCount, buyIn)) {
    if (_stacks.length != seatCount ||
        _stacks.any((stack) => stack < 0) ||
        !canDeal) {
      throw ArgumentError('Expected six stacks with chips for hero and a bot.');
    }
    deal();
  }

  static const seatCount = 6;
  static const hero = 0;
  static const smallBlind = 50;
  static const bigBlind = 100;
  static const buyIn = 10000;

  static BotStyle styleAt(int seat) => BotStyle.values[seat - 1];

  final Random _random;
  final List<int> _stacks;
  final List<BotTableView> _history = [];
  final List<TableAction> _actions = [];
  final List<HeroReview> _review = [];
  late HoldemHand _hand;
  late List<int> _active;
  late int _seed;
  int _button = -1;
  int _number = 0;
  int _revision = 0;
  int _heroBonus = 0;

  List<BotTableView> get history => List.unmodifiable(_history);
  BotTableView get view => BotTableView._(this, _hand.view(viewer: 0));
  bool get canDeal =>
      _stacks[hero] > 0 && _stacks.skip(1).any((stack) => stack > 0);
  bool get canRebuy => _stacks.contains(0);

  void awardHeroBonus(int chips) {
    if (view.complete) throw StateError('The hand is complete.');
    _heroBonus += RangeError.checkNotNegative(chips, 'chips');
  }

  void rebuyBusted() {
    _requireBetweenHands();
    for (var seat = 0; seat < seatCount; seat++) {
      if (_stacks[seat] == 0) _stacks[seat] = buyIn;
    }
  }

  void resetStacks() {
    _requireBetweenHands();
    _stacks.fillRange(0, seatCount, buyIn);
  }

  void deal() {
    _requireBetweenHands();
    if (!canDeal) throw StateError('Rebuy to continue.');
    _active = [
      for (var i = 0; i < seatCount; i++)
        if (_stacks[i] > 0) i,
    ];
    do {
      _button = (_button + 1) % seatCount;
    } while (!_active.contains(_button));
    _actions.clear();
    _review.clear();
    _number++;
    _hand = HoldemHand(
      stacks: _active.map((seat) => _stacks[seat]).toList(),
      button: _active.indexOf(_button),
      smallBlind: smallBlind,
      bigBlind: bigBlind,
      seed: _random.nextInt(1 << 31),
    );
    _update();
  }

  BotTableTurn turn() {
    final actor = _hand.view().actor;
    if (actor == null) throw StateError('The hand is complete.');
    final seat = _active[actor];
    return BotTableTurn._(_revision, _hand.view(viewer: actor),
        seat == hero ? null : styleAt(seat), _seed);
  }

  void applyBotMove(BotTableMove move) {
    if (view.heroTurn || move._id != _revision) {
      throw StateError('Not the current bot turn.');
    }
    _act(move.action);
  }

  void actHero(BotTableTurn turn, PlayerAction action, HeroAnalysis analysis) {
    if (!view.heroTurn || turn._id != _revision) {
      throw StateError('Not the current hero turn.');
    }
    final hand = turn._hand;
    final seat = hand.seats[hand.actor!];
    final risk = switch (action.type) {
      ActionType.call => hand.actions!.toCall,
      ActionType.bet ||
      ActionType.raise =>
        max(0, action.amount! - seat.streetContribution),
      _ => 0,
    };
    final feedback = EvCoach.evaluate(
      action: action.type,
      equity: analysis.equity,
      pot: hand.pot,
      risk: risk,
      toCall: hand.actions!.toCall,
    );
    final play = _act(action, update: false);
    _review.add(HeroReview._(play, analysis.equity, feedback));
    _update();
  }

  TableAction _act(PlayerAction action, {bool update = true}) {
    final hand = _hand.view();
    final index = hand.actor!;
    final old = hand.seats[index].contribution;
    _hand.act(index, action);
    final play = TableAction._(hand.street, _active[index], action,
        _hand.view().seats[index].contribution - old);
    _actions.add(play);
    if (update) _update();
    return play;
  }

  void _requireBetweenHands() {
    if (_number != 0 && !view.complete) {
      throw StateError('Finish the current hand first.');
    }
  }

  void _update() {
    _revision++;
    _seed = _random.nextInt(1 << 31);
    final current = view;
    if (!current.complete) return;
    for (var i = 0; i < seatCount; i++) {
      _stacks[i] = current.seats[i].stack;
    }
    _stacks[hero] += _heroBonus;
    _heroBonus = 0;
    _history.add(current);
  }
}
