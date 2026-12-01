# PokerMind Pro

Supabase is optional. See [Supabase setup](supabase/README.md) to enable
anonymous accounts, progress sync, community Daily puzzles, and the leaderboard.
Without configuration, the lessons, bot table, and locally generated Daily
puzzle remain available.

An offline poker training engine with an English-first app for Android, iOS, and web. Chapters 1 and 2 and the AI practice table are playable.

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

### Try it in a browser

With Flutter and Chrome installed, run from the repository root:

```sh
cd apps/mobile
flutter pub get
flutter run -d chrome
```

No Supabase setup is needed to play Blackjack or to open the lessons, AI table,
and local Daily puzzle from the **Poker** menu. Progress in the browser is specific to the browser profile and site
origin; changing the hostname or port uses separate storage.

### Build and deploy the web app

From `apps/mobile`, build and preview the release locally:

```sh
flutter build web --release
python3 -m http.server 8080 --directory build/web
```

Open [http://localhost:8080](http://localhost:8080). For deployment, upload the
contents of `build/web` to a static host such as Netlify or Vercel. For a
GitHub Pages project site under a repository path, build with
`flutter build web --release --base-href /YOUR-REPO/` and publish `build/web`
as the Pages site. For a custom domain or other root deployment, keep the
default base path (`/`).

For optional cloud features, use the `--dart-define` values documented in
[Supabase setup](supabase/README.md) on the run or build command. Use only the
public publishable (or legacy anon) key; browser builds expose these values
to visitors.

## Engine boundaries

- Import `package:poker_engine/poker_engine.dart`. Card IDs are stable across platforms. The deck, quiz generator, and bot accept seeds. A new `HoldemHand` takes occupied seat stacks and a button position; `view(viewer: seat)` shows only that seat's private cards until showdown. Built-in bots read the same seat view a human does. Bet and raise sizes are the target street contribution, not the amount added.
- Count quizzes use the cards the player has actually seen, not the entire consumed pile. Targets distinguish between cards in the stage; the Spades-only 10-card stage uses rank groups for count questions. The generator prefers targets with three distinct distractors within ±2 and uses the nearest valid extra count only when clamping makes that impossible. Likelihood quizzes compare at least one strictly lower-frequency choice, without padding with ties as answers.
- Draw-hit odds and showdown equity are different. Outs measure next-card category improvement; unknown opponents use board-texture warnings, while known opponents use actual current-street comparisons. Neither guarantees that an out stays ahead on a later street. Equity includes each tie's fractional pot share; exact equity enumerates known-opponent board runouts, while Monte Carlo samples unknown opponents and remaining board cards without replacement. Run large equity jobs in a Dart isolate, e.g. with `Isolate.run`. Do not give the bot a privileged full-deck view.
- The bots implement heuristics, not a solver. The EV coach returns codes and numeric data; the UI can translate the codes. Its static showdown model does not estimate opponents' future actions or fold equity.
- Add translations next to `apps/mobile/lib/l10n/app_en.arb`. Flutter discovers supported locales during generation; add the corresponding localizations to the iOS Runner project so iOS advertises them. Keep screen copy in ARB files and app colors in `lib/theme/app_theme.dart`.

## Blackjack: Rookie, Casino Floor, and Odds & Sharp Play

- The app opens at the table. Choose a virtual chip bet and **Deal** (Enter), then **Hit** (H), **Stand** (S), **Double** (D), or **Split** (P). The local $1,000 practice bankroll has no hearts, account requirement, or ranking and resets on reload. Start a new bankroll if you cannot afford the $10 minimum.
- The dealer stands on all 17s, including soft 17. A two-card blackjack pays 3:2, regular wins pay 1:1, and equal totals push unless only one side has a natural. No insurance or surrender.
- Split matching ranks once, with an equal additional wager. Split aces receive one card each; 21 after any split pays 1:1. Double on any two-card hand (including non-ace splits) with sufficient chips; take one card, then stand. All wagers and payouts use integer cents.
- At 75% penetration, finish the active hand, then reshuffle before the next deal. If a draw cannot be completed because the shoe is empty, return all wagers. Hi-Lo, aces and ten-value counts include exposed cards only; the dealer hole card counts once revealed. Remaining decks use the physical shoe size divided by 52, and true count divides the running count by that number.
- Choose **4-Deck Casino Floor** between hands. Its four discard-tray segments each hold a deck’s worth of cards. The shoe resets between hands after 156 of 208 cards are dealt. Rookie and Casino Floor keep separate shoes, bankrolls, and streaks until reload.
- Every 2–4 hands a Count Pulse pauses play. Tap a choice or press **1–4**; feedback closes automatically or with **Continue**. Rookie asks about played aces, played or remaining 10-value cards, and running count. Casino Floor asks for running or true count. Use exact remaining cards ÷ 52 for true count; round to the nearest integer, with halves away from zero.
- A correct answer adds $1 in virtual bonus chips, doubled from the third consecutive correct answer; a correct answer within six seconds adds another $1. The HUD shows the last speed bonus and total pulse chip bonus, separate from the hand result. A miss resets the count streak; there are no hearts or answer deadlines.
- **Odds & Sharp Play** uses a separate four-deck shoe, bankroll, streak, and the same 75% cut and discard tray. Every 2–4 hands with a player decision, an Odds Pulse interrupts that hand’s first decision. Naturals that skip player actions do not advance the cadence. Play resumes at the same decision after answering.
- Odds pulses ask about busting on a hit or drawing a ten-value card. Options are rounded to the nearest whole percent and at least five percentage points apart. Exact odds use only exposed cards and the public result of the dealer peek: on an ace upcard the unknown hole cannot be a ten, and on a ten upcard it cannot be an ace. The actual hole and shuffled draw order are never used.
- The one-line coach grades each action against four-deck S17 basic strategy (double after split, no surrender) and the six hard-total deviations below. Apply an index only when its action is legal and it replaces the basic-strategy hit; for example, split eights still take priority when splitting is available. Use the shoe’s unrounded Hi-Lo true count. Each correct deviation adds $2 in virtual chips at settlement, separate from the hand result; correct mid-hand pulse bonuses also post at settlement.
- **Poker** opens the existing drills, AI table, Daily, and leaderboard.

| Hard total | Dealer upcard | Do this at or above TC |
|---|---|---|
| 16 | 10-value | Stand at 0 |
| 15 | 10-value | Stand at +4 |
| 12 | 3 | Stand at +2 |
| 12 | 2 | Stand at +3 |
| 10 | 10-value | Double at +4 |
| 11 | Ace | Double at +1 |

### High-Roller Bankroll Run

- Play a separate four-deck shoe with the same 75% cut. Start at $1,000 in virtual chips; one unit is $10. The app saves the balance locally after wagers, settlement, bonuses, and reset. On reload you get a fresh shoe; any already placed but unsettled stakes are not refunded. The shoe and streak are session-only.
- The wager ramp uses the unrounded true count of the shoe about to be played: **below +2 → 1 unit, +2 to below +3 → 2, +3 to below +4 → 4, +4 and up → 8 (the cap)**. A new shoe starts at zero. If the target is unaffordable, use the largest affordable step up to the target. An above-minimum wager at neutral or negative count gives a **Bad Bet** warning without blocking the deal.
- Pre-bet pulses alternate between the real shoe’s true count (rounded as in Casino Floor) and a hypothetical bet-ramp question with **1× Min / 2× / 4× / Max (8×)**. At a cut, use a sizing question rather than ask for the old shoe’s count. Correct count answers earn the usual pulse reward; matching the ramp on the very next wager pays that reward a second time at settlement, regardless of the hand outcome.
- A balance below $10 ends the run. Restart or reset to create a fresh $1,000 run.

### Blackjack sound and haptics

- Open **Table feedback** (the speaker in the table ribbon) to toggle sound and haptics independently. Both are on by default; effects play at a moderate volume. Settings stay on this device. Browsers wait for a gameplay gesture before playing sounds and do not vibrate.
- All Blackjack effects are original synthesized audio. The bundled mono WAV files are generated from scratch by [tool/generate_blackjack_sfx.py](tool/generate_blackjack_sfx.py); run it with Python 3 to regenerate them. No third-party recordings or sound libraries are used.

### Blackjack Run

- **Start Run** opens a seeded nine-floor map. Pick an adjacent lane at each floor. Start with $500 in virtual chips; less than $10 ends the run. Practice tables and Poker remain separate.
- Clear five hands at Rookie, Casino or Sharp; Elite takes six hands, 85% shoe penetration, harder pulse cadence, and a $100 finish. The eight-hand High-Roller Boss requires $150 at the finish. Choose one of three unowned perks after clearing a table. Rest restores chips or doubles an eligible perk's effect, shops sell perks, and events offer a safe reward or a riskier pick.
- The score adds 100 per cleared floor, twice the count-accuracy percentage, the bet-ramp accuracy percentage, and 15 per best-streak step. Bets are graded against the same $10-unit ramp as High-Roller Practice, adjusted for the bankroll and any High Stakes perk. Odds questions can build a streak but do not count toward count accuracy.
- Progress and best score stay on this device. Reload from the map, a perk choice, or the last fully settled hand and its pulse; an interrupted hand is replayed from its opening wager with the same shoe. **Abandon** clears the current run without changing the best score.
- For a short three-floor walkthrough, build with `--dart-define=BLACKJACK_SHORT_RUN=true`. Short runs do not set the best score.

### Blackjack Stats and Daily Challenge

- **End session** shows a compact summary and banks that session in **Stats**. Switching tables or leaving for another page also offers the summary. Stats keeps lifetime metrics, the last 20 sessions, and local top-five count streaks and Daily scores. Run results appear there too; no server or account is needed.
- Pulse accuracy is grouped by aces, tens, running count, true count, odds, and bet sizing. Fast answers are correct answers within six seconds, as a percentage of all answers. Count streaks count only count questions. Strategy grades use the documented S17 baseline and supported count deviations. Wagers use the largest offered and affordable bet at or below the published ramp.
- **Daily** provides a four-deck shoe and pulse generator seeded by the UTC date. Play four hands with a count pulse after each. Starting reserves the day's one scored attempt; leaving it incomplete does not earn a score or extend the streak. Later attempts use the same seed for practice, without changing the Daily ranking. The score adds ending whole-dollar chips, running- and true-count accuracy and ramp percentages, and 15 points per best count-streak step.
- The seven-day strip marks completed scored attempts. Today's streak remains active if you completed yesterday and have not yet played today. Poker progress and rankings remain separate.

## Chapter 1: Card counting

- Train starts with the 10-card stage. Both players start with two cards. On your turn, draw one and pick one of your three cards to discard. The opponent then draws and discards a randomly chosen card face up, keeping two cards hidden. Play until the draw pile runs out; only the latest discard is visible during play.
- A surprise quiz freezes play once, when 40–75% of the deck is drawn. You have 15, 12, or 9 seconds on the 10-, 26-, or 52-card stage respectively. It asks about the unseen count of a rank or suit, or what the opponent is most likely to hold. If the likelihood generator cannot make four choices with one correct answer, the drill uses a count question. The review after a miss shows when matching cards first became visible.
- Each completed player turn gives 10 points and a correct quiz answer adds 100. A correct answer clears the stage and earns two stars, or three for answering within six seconds. A wrong answer or timeout earns one star and costs one heart. You start with five hearts and recover one every 30 minutes; you can finish an active stage at zero hearts, but can't start another until a heart refills.
- The next counting stage unlocks after a clear. The app saves best stars, heart recovery and consecutive days with a finished drill (UTC) locally.

## Chapter 2: Outs and equity

- Clear all three counting stages to unlock Chapter 2. Its four lessons cover counting outs, the Rule of 2 and 4, combo draws, and dirty outs/known-opponent equity. Practice shows the street and unseen-card count; Exam hides the hint. Both modes have ten questions and save the best grade.
- Probability guesses earn S/A/B within 3/6/10 percentage points, respectively, otherwise C. Out counts earn S for an exact answer, A for being one away, otherwise C. Each C answer costs one heart; an active lesson can finish at zero. The ten grades are averaged (S/A/B/C = 3/2/1/0), with stage thresholds of 2.7/2/1 for S/A/B. A stage grade of B or better unlocks the next lesson.
- A flop draw has 47 unseen cards and a turn draw has 46 before any opponent hole cards are known. Two-card hit questions ask about hitting any of today's outs, not backdoor draws or showdown wins. Known-opponent equity enumerates every remaining board and counts a tie as half a win. The catalog accepts curated puzzles and generates more from hand templates with seeded shuffling and suit variations.

## Chapter 3: Hi-Lo counting

Clear Chapter 2 to unlock the one-deck drill, then clear each drill to unlock the next shoe size, up to four decks. Start at zero and keep one running count for the whole drill: add one for ranks 2–6, leave the count unchanged for 7–9, and subtract one for 10–Ace.

Cards appear one at a time, every 650 ms. A drill has four checkpoints, each after another six cards per deck. The first and third ask for the running count; the second and fourth ask for the true count. Divide the running count by the exact decks remaining (cards left ÷ 52), then round to the nearest integer, with halves away from zero.

Each answer has 15 seconds. A wrong or late answer costs one heart, and the run ends if no hearts remain. Four correct answers earn three stars; three earn two and clear the stage; fewer earn one. Best stars are saved locally and sync when Supabase is configured and the Chapter 3 migration is applied.

## Chapter 3: Hand ranges

Hand ranges unlock after Chapter 2, independently of Hi-Lo. Read the position, player style, and action in each six- or nine-player scenario, then tap or drag across the 13×13 matrix to paint hands. Start on a painted cell to erase. Pairs are on the diagonal, suited hands are above it, and offsuit hands are below it. There is no timer.

The review shows matching cells in filled green, missed cells in outlined green, and extra cells in red. The score is matching combinations divided by all combinations in either range, so adding unrelated hands lowers the score. Pairs have six combos, suited hands four, and offsuit hands twelve before removing known board cards. These are authored model ranges, not solver charts or claims about how every player acts.

Earn three stars at 80% overlap or two at 50%. A lower score earns one star and costs a heart. Two stars unlock the next range scenario. Best stars are saved locally and can sync after applying the range-progress migration.

## Practice: AI Table

- Play offline six-max No-Limit Hold’em with 50/100 blinds and 10,000 chips per seat. Nit, TAG, LAG, Station, and Maniac use their existing profiles and estimate equity with seeded Monte Carlo without seeing opponents’ hole cards. The dealer button rotates between hands; busted seats sit out until rebought. Stacks and hand history last for the current table session.
- The optional HUD shows estimated showdown equity against random live opponents, call pot odds (call ÷ [pot + call]), and next-card hand improvements on the flop and turn. Board-only improvements are not counted, and outs are not guaranteed winners. The result sheet awards main and side pots, shows any uncalled refunds, and reviews each decision with a simplified EV model. It flags folds when checking was free or when estimated equity exceeded the pot odds by at least five percentage points.
- Bot decisions and hero analysis use Flutter's `compute` on native platforms. On web, the app yields to the browser before each simulation and uses fewer Monte Carlo samples; equity estimates may vary more.
