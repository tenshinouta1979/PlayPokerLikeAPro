import 'dart:convert';

import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

BlackjackRun restore(BlackjackRun run) => BlackjackRun.fromJson(
      jsonDecode(jsonEncode(run.toJson())) as Map<String, dynamic>,
    );

void play(BlackjackRun run, BlackjackSession game) {
  const bet = 1000;
  const bonus = 200;
  final actions = <BlackjackAction>[];
  game.startHand(bet);
  if (game.phase == BlackjackPhase.player) {
    actions.add(BlackjackAction.stand);
    game.act(actions.single);
  }
  while (game.phase == BlackjackPhase.dealer) {
    game.advanceDealer();
  }
  game.creditTrainingBonus(bonus);
  run.settle(game, bet, actions, bonus, ramp: true);
}

void main() {
  test('map branches by lane, is seeded, and ends in a boss', () {
    final run = BlackjackRun(42);
    expect(run.row(1), BlackjackRun(42).row(1));
    expect(run.row(8).single.stop, RunStop.boss);
    expect(run.reachable(run.row(1).first), false);
    run.enter(run.row(0).single);
    final game = run.table();
    for (var i = 0; i < run.handGoal; i++) {
      play(run, game);
    }
    run.choose(run.offers.first);
    run.enter(run.row(1).first);
    run.service(false);
    expect(run.reachable(run.row(2).last), false);
    expect(run.reachable(run.row(2)[1]), true);
  });

  test('checkpoint restores the same bankroll, visible count and next hand',
      () {
    final run = BlackjackRun(51)..perks.add(RunPerk.shield);
    run.enter(run.row(0).single);
    final game = run.table();
    play(run, game);
    run.answer(true, count: true);
    expect(run.answer(false, count: true), true);
    final copy = restore(run);
    final restored = copy.table();
    expect(copy.countAccuracy, 50);
    expect(copy.bestStreak, 1);
    expect(copy.wagerAccuracy, 100);
    expect(copy.answer(false, count: true), false);
    expect(restored.bankroll, game.bankroll);
    expect(restored.shoe.exposedCards, game.shoe.exposedCards);
    game.startHand(1000);
    restored.startHand(1000);
    expect(restored.playerHands, game.playerHands);
  });

  test('short run survives reward reload and records victory', () {
    var run = BlackjackRun(100, short: true);
    while (!run.ended) {
      run.enter(run.row(run.cleared).firstWhere(run.reachable));
      if (run.isTable) {
        final game = run.table();
        for (var i = 0; i < run.handGoal; i++) {
          play(run, game);
        }
        expect(run.reward, true);
        run = restore(run);
        expect(run.offers, hasLength(3));
        run.choose(run.offers.first);
      } else {
        run.service(false);
      }
    }
    expect(run.won, true);
    expect(run.cleared, 3);
    expect(run.perks, hasLength(2));
    expect(run.score, greaterThan(300));
  });

  test('rest upgrades an owned perk once and persists the stronger effect', () {
    final run = BlackjackRun(100, short: true)..perks.add(RunPerk.shelter);
    run.enter(run.row(0).single);
    final game = run.table();
    for (var i = 0; i < run.handGoal; i++) {
      play(run, game);
    }
    run.choose(run.offers.first);
    run.enter(run.row(1).singleWhere((n) => n.stop == RunStop.rest));
    expect(run.restRecovery, 6500);
    run.upgrade(RunPerk.shelter);
    final copy = restore(run);
    expect(copy.restRecovery, 9000);
    expect(copy.restUpgrades, isNot(contains(RunPerk.shelter)));
  });
}
