import 'dart:isolate';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

void main() {
  test('six seats play a reproducible hand through showdown and rotate button',
      () {
    final first = _showdown();
    final second = BotTableSession(seed: first.$1);
    _finish(second);
    final result = first.$2.view;
    expect(result.board, hasLength(5));
    expect(result.seats.map((seat) => seat.stack),
        second.view.seats.map((seat) => seat.stack));
    expect(_log(result), _log(second.view));
    expect(result.board, second.view.board);
    expect(result.seats.fold(0, (sum, seat) => sum + seat.stack), 60000);
    expect(result.review.map((review) => review.play),
        result.actions.where((action) => action.seat == BotTableSession.hero));
    expect(result.review, isNotEmpty);
    first.$2.deal();
    expect(first.$2.view.number, 2);
    expect(first.$2.view.seats[1].position, TablePosition.button);
    expect(
        first.$2.view.seats
            .skip(1)
            .every((seat) => seat.hand!.holeCards.isEmpty),
        isTrue);
    expect(first.$2.history.single.actions, result.actions);
  });

  test('short stacks run out a main and side pot and allow rebuys', () {
    BotTableSession? session;
    for (var seed = 0; seed < 60; seed++) {
      final candidate =
          BotTableSession(seed: seed, stacks: [20, 50, 100, 100, 100, 100]);
      _finish(candidate);
      if (candidate.canRebuy &&
          candidate.view.awards.where((award) => !award.isRefund).length > 1 &&
          candidate.view.board.length == 5) {
        session = candidate;
        break;
      }
    }
    expect(session, isNotNull);
    final table = session!;
    final result = table.view;
    expect(result.seats.fold(0, (sum, seat) => sum + seat.stack), 470);
    var level = 0;
    for (final award in result.awards) {
      expect(award.shares.values.fold(0, (sum, share) => sum + share),
          award.amount);
      final participants =
          result.seats.where((seat) => seat.hand!.contribution > level).length;
      level += award.amount ~/ participants;
      if (!award.isRefund) {
        for (final seat in award.shares.keys) {
          expect(result.seats[seat].hand!.folded, isFalse);
          expect(result.seats[seat].hand!.contribution,
              greaterThanOrEqualTo(level));
        }
      }
    }
    expect(table.canRebuy, isTrue);
    table.rebuyBusted();
    expect(table.canRebuy, isFalse);
    table.resetStacks();
    table.deal();
    expect(
        table.view.seats.fold(table.view.pot, (sum, seat) => sum + seat.stack),
        60000);
  });

  test('turn snapshots cross an isolate and a bot move cannot be applied twice',
      () async {
    final table = BotTableSession(seed: 15);
    final turn = table.turn();
    final move = await Isolate.run(() => decideBotTableTurn(turn));
    table.applyBotMove(move);
    expect(() => table.applyBotMove(move), throwsStateError);
    expect(() => table.resetStacks(), throwsStateError);
    while (!table.view.heroTurn) {
      table.applyBotMove(decideBotTableTurn(table.turn()));
    }
    final view = table.view;
    expect(view.potOdds, view.legal!.toCall / (view.pot + view.legal!.toCall));
    expect(view.targetForPotFraction(.33),
        inInclusiveRange(view.legal!.minTo!, view.legal!.maxTo!));
    final heroTurn = table.turn();
    final analysis = await Isolate.run(() => analyzeBotTableHero(heroTurn));
    table.actHero(heroTurn, const PlayerAction.call(), analysis);
    expect(table.view.review.single.feedback.requiredEquity, view.potOdds);
  });
}

(int, BotTableSession) _showdown() {
  for (var seed = 0; seed < 30; seed++) {
    final table = BotTableSession(seed: seed);
    _finish(table);
    if (table.view.board.length == 5 && table.view.review.isNotEmpty) {
      return (seed, table);
    }
  }
  throw StateError('Expected a showdown with at least one hero decision.');
}

Iterable<Object> _log(BotTableView view) => view.actions.map(
      (play) => (play.street, play.seat, play.action.type, play.action.amount),
    );

void _finish(BotTableSession table) {
  var actions = 0;
  while (!table.view.complete) {
    expect(actions++, lessThan(150));
    final view = table.view;
    final turn = table.turn();
    if (view.heroTurn) {
      final analysis = analyzeBotTableHero(turn);
      table.actHero(
          turn,
          view.legal!.canCheck
              ? const PlayerAction.check()
              : const PlayerAction.call(),
          analysis);
    } else {
      table.applyBotMove(decideBotTableTurn(turn));
    }
  }
}
