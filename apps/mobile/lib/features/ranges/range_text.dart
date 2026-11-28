import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';

String rangeStageLabel(AppLocalizations text, RangeStage stage) =>
    switch (stage) {
      RangeStage.earlyOpen => text.rangeEarly,
      RangeStage.buttonOpen => text.rangeButton,
      RangeStage.smallBlindThreeBet => text.rangeThreeBet,
      RangeStage.bigBlindCheckRaise => text.rangeCheckRaise,
    };

String rangeScenario(AppLocalizations text, RangeStage stage) =>
    switch (stage) {
      RangeStage.earlyOpen => text.rangeEarlyScenario,
      RangeStage.buttonOpen => text.rangeButtonScenario,
      RangeStage.smallBlindThreeBet => text.rangeThreeBetScenario,
      RangeStage.bigBlindCheckRaise => text.rangeCheckRaiseScenario,
    };
