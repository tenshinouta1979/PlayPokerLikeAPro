import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';

String runStopLabel(AppLocalizations t, RunStop stop) => switch (stop) {
  RunStop.rookie => t.bjRookie,
  RunStop.casino => t.bjCasino,
  RunStop.sharp => t.bjSharp,
  RunStop.elite => t.runElite,
  RunStop.rest => t.runRest,
  RunStop.shop => t.runShop,
  RunStop.event => t.runEvent,
  RunStop.boss => t.runBoss,
};

(String, String) runPerkCopy(AppLocalizations t, RunPerk perk) =>
    switch (perk) {
      RunPerk.ledger => (t.runLedgerName, t.runLedgerEffect),
      RunPerk.focus => (t.runFocusName, t.runFocusEffect),
      RunPerk.shield => (t.runShieldName, t.runShieldEffect),
      RunPerk.cashback => (t.runCashbackName, t.runCashbackEffect),
      RunPerk.push => (t.runPushName, t.runPushEffect),
      RunPerk.cap => (t.runCapName, t.runCapEffect),
      RunPerk.shelter => (t.runShelterName, t.runShelterEffect),
      RunPerk.discount => (t.runDiscountName, t.runDiscountEffect),
      RunPerk.bounty => (t.runBountyName, t.runBountyEffect),
      RunPerk.hint => (t.runHintName, t.runHintEffect),
    };

String runPerkLabel(AppLocalizations t, RunPerk perk) =>
    runPerkCopy(t, perk).$1;
