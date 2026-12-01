import 'dart:math';

import 'blackjack.dart';
import 'blackjack_bankroll.dart';
import 'blackjack_pulse.dart';
import 'blackjack_stats.dart';

enum RunStop { rookie, casino, sharp, elite, rest, shop, event, boss }

enum RunPerk {
  ledger(1200),
  focus(1800),
  shield(2200),
  cashback(2000),
  push(1600),
  cap(1200),
  shelter(1400),
  discount(1400),
  bounty(1800),
  hint(1600);

  const RunPerk(this.price);
  final int price;
}

typedef RunNode = ({int floor, int lane, RunStop stop});
typedef _HandLog = ({int bet, List<BlackjackAction> actions, int bonus});

final class BlackjackRun {
  BlackjackRun(this.seed, {this.short = false, this.statsId});

  static const startingChips = 50000;
  final int seed;
  final bool short;
  final String? statsId;
  int chips = startingChips;
  int cleared = 0;
  int lane = 1;
  int hands = 0;
  int countAnswers = 0, correctCounts = 0, wagers = 0, correctWagers = 0;
  int bestStreak = 0, streak = 0;
  bool shieldUsed = false;
  bool reward = false, ended = false, won = false;
  RunNode? node;
  final perks = <RunPerk>{};
  final _upgrades = <RunPerk>{};
  final _played = <_HandLog>[];
  BlackjackMetrics metrics = BlackjackMetrics();
  int _tableChips = 0;

  int get floors => short ? 3 : 9;
  int get countAccuracy =>
      countAnswers == 0 ? 0 : (100 * correctCounts / countAnswers).round();
  int get wagerAccuracy =>
      wagers == 0 ? 0 : (100 * correctWagers / wagers).round();
  int get score =>
      cleared * 100 + countAccuracy * 2 + wagerAccuracy + bestStreak * 15;
  int get handGoal => short
      ? 2
      : node?.stop == RunStop.boss
          ? 8
          : node?.stop == RunStop.elite
              ? 6
              : 5;
  bool get isTable => switch (node?.stop) {
        RunStop.rookie ||
        RunStop.casino ||
        RunStop.sharp ||
        RunStop.elite ||
        RunStop.boss =>
          true,
        _ => false,
      };
  int get pulseSeed => (seed ^ ((cleared + 1) * 8123) ^ lane) & 0x7fffffff;
  int get bankrollGoal => short
      ? highRollerUnit
      : switch (node?.stop) {
          RunStop.elite => 10000,
          RunStop.boss => 15000,
          _ => highRollerUnit,
        };

  int wagerTarget(BlackjackSession game) {
    final count = highRollerWagerCount(game);
    final units = highRollerRamp(count);
    final extra = count >= 3 && perks.contains(RunPerk.cap) ? 1 : 0;
    return [1, 2, 4, if (extra > 0) 5, 8, if (extra > 0) 9].lastWhere(
          (x) => x <= units + extra && x * highRollerUnit <= game.bankroll,
          orElse: () => 0,
        ) *
        highRollerUnit;
  }

  int perkLevel(RunPerk perk) => _upgrades.contains(perk)
      ? 2
      : perks.contains(perk)
          ? 1
          : 0;

  List<RunPerk> get restUpgrades => [
        for (final perk in [
          RunPerk.focus,
          RunPerk.cashback,
          RunPerk.push,
          RunPerk.shelter,
          RunPerk.discount,
          RunPerk.bounty
        ])
          if (perkLevel(perk) == 1) perk,
      ];

  int get restRecovery => 4000 + 2500 * perkLevel(RunPerk.shelter);

  void upgrade(RunPerk perk) {
    if (ended || node?.stop != RunStop.rest || !restUpgrades.contains(perk)) {
      throw StateError('Cannot upgrade perk.');
    }
    _upgrades.add(perk);
    _clear();
  }

  int pulseBonus(BlackjackPulseReward reward) =>
      reward.correct && reward.speedBonus > 0
          ? 100 * perkLevel(RunPerk.focus)
          : 0;

  List<RunNode> row(int floor) {
    if (floor == 0) return [(floor: floor, lane: 1, stop: RunStop.rookie)];
    if (floor == floors - 1)
      return [(floor: floor, lane: 1, stop: RunStop.boss)];
    final random = Random(seed ^ (floor * 4099));
    final types = (floor % 2 == 0
        ? [RunStop.sharp, RunStop.elite, RunStop.casino]
        : [RunStop.rest, RunStop.shop, RunStop.event])
      ..shuffle(random);
    return [
      for (var i = 0; i < 3; i++) (floor: floor, lane: i, stop: types[i])
    ];
  }

  bool reachable(RunNode next) =>
      !ended &&
      !reward &&
      node == null &&
      next.floor == cleared &&
      (next.lane - lane).abs() <= 1 &&
      row(cleared).contains(next);

  void enter(RunNode next) {
    if (!reachable(next)) throw StateError('Unreachable run node.');
    node = next;
    lane = next.lane;
    _tableChips = chips;
    _played.clear();
    hands = 0;
    shieldUsed = false;
  }

  BlackjackSession table() {
    if (!isTable || reward || ended) throw StateError('No active table.');
    final stop = node!.stop;
    final game = BlackjackSession(
      shoe: BlackjackShoe(
          deckCount: stop == RunStop.rookie ? 1 : 4,
          seed: pulseSeed,
          penetration: stop == RunStop.elite ? 85 : 75),
      startingBankroll: _tableChips,
    );
    for (final hand in _played) {
      game.startHand(hand.bet);
      for (final action in hand.actions) {
        game.act(action);
      }
      while (game.phase == BlackjackPhase.dealer) {
        game.advanceDealer();
      }
      game.creditTrainingBonus(hand.bonus);
    }
    return game;
  }

  int handBonus(BlackjackSession game) =>
      (perks.contains(RunPerk.push)
          ? game.results.where((h) => h.outcome == BlackjackOutcome.push).fold(
              0, (sum, h) => sum + h.wager * perkLevel(RunPerk.push) ~/ 10)
          : 0) +
      (game.net < 0 ? 100 * perkLevel(RunPerk.cashback) : 0);

  void settle(
      BlackjackSession game, int bet, List<BlackjackAction> actions, int bonus,
      {required bool ramp}) {
    if (!isTable || reward || ended || game.phase != BlackjackPhase.settled) {
      throw StateError('No hand to checkpoint.');
    }
    _played.add((bet: bet, actions: List.of(actions), bonus: bonus));
    chips = game.bankroll;
    metrics.hands++;
    metrics.net = chips - startingChips;
    metrics.decision(BlackjackSkill.ramp, ramp);
    hands++;
    wagers++;
    if (ramp) correctWagers++;
    if (chips < highRollerUnit) {
      ended = true;
    } else if (hands >= handGoal) {
      ended = chips < bankrollGoal;
      reward = !ended;
    }
  }

  bool answer(bool correct, {required bool count}) {
    if (count) {
      countAnswers++;
      if (correct) correctCounts++;
    }
    if (correct) {
      streak++;
      bestStreak = max(streak, bestStreak);
    } else if (perks.contains(RunPerk.shield) && !shieldUsed) {
      shieldUsed = true;
      return true;
    } else {
      streak = 0;
    }
    return false;
  }

  List<RunPerk> get offers {
    final pool = RunPerk.values.where((perk) => !perks.contains(perk)).toList()
      ..shuffle(Random(pulseSeed ^ 8009));
    return pool.take(3).toList();
  }

  int price(RunPerk perk) =>
      perk.price * (4 - perkLevel(RunPerk.discount)) ~/ 4;

  void choose(RunPerk perk) {
    if (!offers.contains(perk) || ended) throw StateError('Unavailable perk.');
    if (!reward) {
      if (node?.stop != RunStop.shop || chips - price(perk) < highRollerUnit) {
        throw StateError('Cannot buy perk.');
      }
      chips -= price(perk);
    }
    perks.add(perk);
    _clear();
  }

  void service(bool alternative) {
    if (ended) throw StateError('Run ended.');
    switch (node?.stop) {
      case RunStop.rest:
        chips += restRecovery;
      case RunStop.event:
        chips +=
            alternative ? (Random(pulseSeed).nextBool() ? 5000 : -1000) : 1500;
      case RunStop.shop:
        break;
      default:
        throw StateError('Not a service node.');
    }
    _clear();
  }

  void skipReward() {
    if (!reward) throw StateError('No reward to skip.');
    _clear();
  }

  void _clear() {
    if (isTable) chips += 700 * perkLevel(RunPerk.bounty);
    cleared++;
    node = null;
    reward = false;
    _played.clear();
    ended = chips < highRollerUnit || cleared == floors;
    won = cleared == floors;
    metrics.net = chips - startingChips;
  }

  Map<String, Object?> toJson() => {
        'seed': seed,
        'short': short,
        'statsId': statsId,
        'chips': chips,
        'floor': cleared,
        'lane': lane,
        'active': node != null,
        'hands': hands,
        'start': _tableChips,
        'counts': countAnswers,
        'correct': correctCounts,
        'wagers': wagers,
        'ramp': correctWagers,
        'best': bestStreak,
        'streak': streak,
        'shield': shieldUsed,
        'reward': reward,
        'ended': ended,
        'won': won,
        'metrics': metrics.toJson(),
        'perks': perks.map((p) => p.name).toList(),
        'upgrades': _upgrades.map((p) => p.name).toList(),
        'played': [
          for (final h in _played)
            [h.bet, h.actions.map((a) => a.name).toList(), h.bonus]
        ],
      };

  factory BlackjackRun.fromJson(Map<String, dynamic> json) {
    final run = BlackjackRun(json['seed'] as int,
        short: json['short'] as bool, statsId: json['statsId'] as String?)
      ..chips = json['chips'] as int
      ..cleared = json['floor'] as int
      ..lane = json['lane'] as int
      ..hands = json['hands'] as int
      .._tableChips = json['start'] as int
      ..countAnswers = json['counts'] as int
      ..correctCounts = json['correct'] as int
      ..wagers = json['wagers'] as int
      ..correctWagers = json['ramp'] as int
      ..bestStreak = json['best'] as int
      ..streak = json['streak'] as int
      ..shieldUsed = json['shield'] as bool
      ..reward = json['reward'] as bool
      ..ended = json['ended'] as bool
      ..won = json['won'] as bool;
    if (json['metrics'] case final Map<String, dynamic> metrics) {
      run.metrics = BlackjackMetrics.fromJson(metrics);
    }
    if (json['active'] as bool)
      run.node = run.row(run.cleared).singleWhere((n) => n.lane == run.lane);
    run.perks.addAll(
        (json['perks'] as List).map((p) => RunPerk.values.byName(p as String)));
    run._upgrades.addAll((json['upgrades'] as List? ?? const [])
        .map((p) => RunPerk.values.byName(p as String)));
    for (final item in json['played'] as List) {
      final h = item as List;
      run._played.add((
        bet: h[0] as int,
        actions: (h[1] as List)
            .map((a) => BlackjackAction.values.byName(a as String))
            .toList(),
        bonus: h[2] as int
      ));
    }
    return run;
  }
}
