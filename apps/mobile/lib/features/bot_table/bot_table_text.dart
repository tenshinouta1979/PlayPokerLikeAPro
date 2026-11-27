import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';

String chips(AppLocalizations text, int amount) =>
    NumberFormat.decimalPattern(text.localeName).format(amount);

String equity(AppLocalizations text, double value) =>
    NumberFormat.decimalPercentPattern(
      locale: text.localeName,
      decimalDigits: 1,
    ).format(value);

String playerName(AppLocalizations text, int seat) {
  if (seat == BotTableSession.hero) return text.botHero;
  return switch (BotTableSession.styleAt(seat)) {
    BotStyle.nit => text.botNit,
    BotStyle.tag => text.botTag,
    BotStyle.lag => text.botLag,
    BotStyle.station => text.botStation,
    BotStyle.maniac => text.botManiac,
  };
}

String positionName(AppLocalizations text, TablePosition? position) =>
    switch (position) {
      TablePosition.button => text.botButton,
      TablePosition.smallBlind => text.botSmallBlind,
      TablePosition.bigBlind => text.botBigBlind,
      TablePosition.underTheGun => text.botUtg,
      TablePosition.hijack => text.botHijack,
      TablePosition.cutoff => text.botCutoff,
      null => text.botSittingOut,
    };

String streetName(AppLocalizations text, BettingStreet street) =>
    switch (street) {
      BettingStreet.preflop => text.botPreflop,
      BettingStreet.flop => text.botFlop,
      BettingStreet.turn => text.botTurn,
      BettingStreet.river => text.botRiver,
      BettingStreet.complete => text.botComplete,
    };

String playName(AppLocalizations text, TableAction play) =>
    switch (play.action.type) {
      ActionType.fold => text.botFold,
      ActionType.check => text.botCheck,
      ActionType.call => text.botCall(chips(text, play.chipsAdded)),
      ActionType.bet => text.botBetTo(chips(text, play.action.amount!)),
      ActionType.raise => text.botRaiseTo(chips(text, play.action.amount!)),
    };

String feedbackText(AppLocalizations text, CoachCode code) => switch (code) {
  CoachCode.ok => text.botCoachOk,
  CoachCode.missedValue => text.botCoachValue,
  CoachCode.negativeEvCall => text.botCoachNegative,
  CoachCode.foldWhenCheckAvailable => text.botCoachFreeFold,
  CoachCode.foldAbovePotOdds => text.botCoachHighEquityFold,
};
