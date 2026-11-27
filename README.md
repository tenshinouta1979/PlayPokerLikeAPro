# PokerMind Pro

An offline poker training engine with an English-first mobile shell for Android and iOS. The current milestone focuses on game rules and calculations, not a playable mobile campaign.

| Location | Responsibility |
| --- | --- |
| `packages/poker_engine` | Pure Dart cards, counting quizzes, Hold'em hand ranking, odds and equity, ranges, bots, betting, and coaching. No Flutter or platform dependencies. |
| `apps/mobile` | Flutter host, design tokens, localized Train/Practice/Stats/Profile tabs, and replaceable feature screens. |

## Run

Install Flutter 3.44.4 (Dart 3.12.2) or a compatible newer SDK. Running natively requires an Android device/emulator and Android SDK, or Xcode and an iOS device/simulator on macOS.

```sh
cd packages/poker_engine
dart pub get
dart analyze
dart test

cd ../../apps/mobile
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter run
```

## Engine boundaries

- Import `package:poker_engine/poker_engine.dart`. Card IDs are stable across platforms. The deck, quiz generator, and bot accept seeds. A new `HoldemHand` takes occupied seat stacks and a button position; `view(viewer: seat)` shows only that seat's private cards until showdown. Built-in bots read the same seat view a human does. Bet and raise sizes are the target street contribution, not the amount added.
- Count quizzes use the cards the player has actually seen, not the entire consumed pile. Count options stay within stage limits; when three distinct in-range distractors within ±2 are impossible, the generator picks other valid counts. Likelihood quizzes compare at least one strictly lower-frequency choice, without padding with ties as answers.
- Draw-hit odds and showdown equity are different. Outs measure next-card category improvement; unknown opponents use board-texture warnings, while known opponents use actual current-street comparisons. Neither guarantees that an out stays ahead on a later street. Equity includes each tie's fractional pot share; exact equity enumerates known-opponent board runouts, while Monte Carlo samples unknown opponents and remaining board cards without replacement. Run large equity jobs in a Dart isolate, e.g. with `Isolate.run`. Do not give the bot a privileged full-deck view.
- The bots implement heuristics, not a solver. The EV coach returns codes and numeric data; the UI can translate the codes. Its static showdown model does not estimate opponents' future actions or fold equity.
- Add translations next to `apps/mobile/lib/l10n/app_en.arb`. Flutter discovers supported locales during generation; add the corresponding localizations to the iOS Runner project so iOS advertises them. Keep screen copy in ARB files and app colors in `lib/theme/app_theme.dart`.

Playable training screens, progression and stats, the daily puzzle, online services, and monetization are future roadmap work.
