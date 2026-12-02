# PokerMind Pro

Supabase is optional. See [Supabase setup](supabase/README.md) to enable
anonymous accounts, progress sync, community Daily puzzles, and the leaderboard.
Without configuration, the lessons, bot table, and locally generated Daily
puzzle remain available.

An English-first Blackjack and Hold’em trainer for Android, iOS, and web. Both games open directly onto playable tables.

| Location | Responsibility |
| --- | --- |
| `packages/poker_engine` | Pure Dart cards, counting quizzes, Hold'em hand ranking, odds and equity, ranges, bots, betting, and coaching. No Flutter or platform dependencies. |
| `apps/mobile` | Flutter host, localized game screens, shared table art, and local progress. |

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

No Supabase setup is needed to play Blackjack or Hold’em. Choose **Blackjack** (1) or **Poker** (2) on the title screen; **Home** returns to game selection. Progress in the browser is specific to the browser profile and site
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

- Choose **Blackjack** on the title screen to open the table. Choose a virtual chip bet and **Deal** (Enter), then **Hit** (H), **Stand** (S), **Double** (D), or **Split** (P). The local $1,000 practice bankroll has no hearts, account requirement, or ranking and resets on reload. Start a new bankroll if you cannot afford the $10 minimum.
- The dealer stands on all 17s, including soft 17. A two-card blackjack pays 3:2, regular wins pay 1:1, and equal totals push unless only one side has a natural. No insurance or surrender.
- Split matching ranks once, with an equal additional wager. Split aces receive one card each; 21 after any split pays 1:1. Double on any two-card hand (including non-ace splits) with sufficient chips; take one card, then stand. All wagers and payouts use integer cents.
- At 75% penetration, finish the active hand, then reshuffle before the next deal. If a draw cannot be completed because the shoe is empty, return all wagers. Hi-Lo, aces and ten-value counts include exposed cards only; the dealer hole card counts once revealed. Remaining decks use the physical shoe size divided by 52, and true count divides the running count by that number.
- Choose **4-Deck Casino Floor** between hands. Its four discard-tray segments each hold a deck’s worth of cards. The shoe resets between hands after 156 of 208 cards are dealt. Rookie and Casino Floor keep separate shoes, bankrolls, and streaks until reload.
- Every 2–4 hands a Count Pulse pauses play. Tap a choice or press **1–4**; feedback closes automatically or with **Continue**. Rookie asks about played aces, played or remaining 10-value cards, and running count. Casino Floor asks for running or true count. Use exact remaining cards ÷ 52 for true count; round to the nearest integer, with halves away from zero.
- A correct answer adds $1 in virtual bonus chips, doubled from the third consecutive correct answer; a correct answer within six seconds adds another $1. The HUD shows the last speed bonus and total pulse chip bonus, separate from the hand result. A miss resets the count streak; there are no hearts or answer deadlines.
- **Odds & Sharp Play** uses a separate four-deck shoe, bankroll, streak, and the same 75% cut and discard tray. Every 2–4 hands with a player decision, an Odds Pulse interrupts that hand’s first decision. Naturals that skip player actions do not advance the cadence. Play resumes at the same decision after answering.
- Odds pulses ask about busting on a hit or drawing a ten-value card. Options are rounded to the nearest whole percent and at least five percentage points apart. Exact odds use only exposed cards and the public result of the dealer peek: on an ace upcard the unknown hole cannot be a ten, and on a ten upcard it cannot be an ace. The actual hole and shuffled draw order are never used.
- The one-line coach grades each action against four-deck S17 basic strategy (double after split, no surrender) and the six hard-total deviations below. Apply an index only when its action is legal and it replaces the basic-strategy hit; for example, split eights still take priority when splitting is available. Use the shoe’s unrounded Hi-Lo true count. Each correct deviation adds $2 in virtual chips at settlement, separate from the hand result; correct mid-hand pulse bonuses also post at settlement.
- **Poker** opens the live Hold’em table.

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

## Poker: Live Hold’em

- **Poker** starts an offline six-max No-Limit Hold’em hand. Stacks start at 10,000 chips with 50/100 blinds. The five bot personas play without seeing opponents’ hole cards. The button rotates, and busted seats sit out unless rebought.
- Use **F** to fold, **C** to check/call, and **R** to open bet sizing. **1**–**4** play 33% pot, 75% pot, pot, or all-in, bounded by the legal target. After the hand, **Enter** deals again. Touch buttons do the same.
- The table shows the board, latest seat actions, showdown cards, and payouts, including shares from side pots. Turn on the optional equity/pot-odds/outs HUD in Table settings. Sound and haptics settings are shared with Blackjack.
- **Beginner coaching:** Before the shared cards arrive, the fixed Coach panel names your two cards, explains the suggested action, and gives one thing to watch for next. Status updates never replace the comment. Earlier decisions stay in the scrollable panel, and the hand’s grade tally stays visible until you make a decision in the next hand. Press **G** for the color-coded chart of all 169 starting hands. The last 100 Good or Okay decisions count toward the 70% target. Use the title screen to switch between English and Korean; the choice is saved on this device.
- **Beginner grading model:** The preflop chart teaches five tiers. Premium raises, Strong raises first or calls after a raise, and Conditional raises first or folds after a raise (small and middle pairs may call to look for three of a kind). Trap and Fold it save their chips. If checking is free, the coach never suggests folding. This is a simplified two-state guide, not a position-, bet-size-, or stack-aware chart. Postflop compares the chosen action with fold, check/call, and legal table sizings using seeded persona-range EV. An EV gap within 5% of the current pot is Okay. When multiway, the estimate is capped at the table's multiway equity and assumes no fold equity; it does not model future betting, side-pot equity or implied odds.
- **Poker Pulses** pause eligible flop or turn decisions every 2–4 hands. Tap a card or press **1**–**4**. The six drills cover outright win chance against likely holdings, break-even pot odds followed by call/fold with supplied estimated equity, draw odds, best action, bet sizing and the EV of a call. Neither the call threshold nor EV is supplied on the call/fold follow-up.
- **Likely holdings:** Heads-up drills remove known cards and sample 320 seeded, weighted combinations and runouts. A preflop raise uses the persona’s ranked PFR range, a call uses VPIP, and a check weights hands outside PFR 2×. An unacted blind has no preflop filter. A postflop bet/raise weights two pair or better 4× and a pair 2×; a call weights either 2×. Weights use the current board. No hidden bot cards are read, and these are coaching estimates, not the bots’ actual policies. Win chance counts outright wins; equity credits ties as half a win.
- **Draw odds:** Count current flush or straight outs, not backdoor draws or the chance of winning. Feedback gives the exact probability of hitting at least one current out, plus the rule-of-2-and-4 estimate (outs × 2 on the turn or × 4 on the flop).
- **One-decision EV:** Fold is zero; call EV is equity × (pot + call) − call. A legal half-pot or pot raise adds that fraction of the pot after calling. The model assumes the opponent folds (you take the current pot) or calls (then both players check down), with no future bets or rake. Base fold rates for half-pot/pot are Nit 45/60%, TAG 35/50%, LAG 28/42%, Station 12/22%, and Maniac 22/35%. Add 20 points for high card, no change for one pair, and subtract 30 for two pair or better; clamp to 2–95%. Close rankings and raises that rely on folds rather than value when called are skipped.
- **Sizing:** Given an opponent’s hypothetical turn draw equity, find the smallest legal bet that makes their immediate call unprofitable. The price they face is bet ÷ (pot + 2 × bet); assume one opponent, no implied odds, and that hitting wins. The call EV drill likewise supplies a hypothetical equity rather than revealing live hand information.
- A correct pulse earns 25 chips, plus 10 if answered within six seconds and 10 per preceding streak step (up to four). Quiz chips are added for the next hand so the current stack and actions stay unchanged. A miss only resets the quiz streak.
- Previous lessons, drills, the Poker Daily puzzle and rankings remain available through the secondary **Training** link.
