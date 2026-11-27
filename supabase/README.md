# Supabase setup

PokerMind Pro works locally without Supabase. The app never needs a service-role
key or database password.

1. Create a project in the Supabase dashboard. In Authentication settings,
   enable anonymous sign-ins and the email provider. Configure SMTP so players
   can receive email; the default sender is restricted. For an exposed project,
   review the anonymous sign-in rate limit before launch.
2. In Authentication → Email Templates → Change Email Address, include the
   one-time code via `{{ .Token }}` in the message body. Profile verifies this
   code in the app (no deep link is required). Linking uses an email change on
   the active anonymous user to keep its existing user ID and cloud progress.
   This app does not yet offer a sign-in or account recovery screen.
3. Install the [Supabase CLI](https://supabase.com/docs/guides/cli) and run
   these commands from the repository root. Run `init` only if you have not
   already configured this checkout.

   ```sh
   supabase init
   supabase login
   supabase link --project-ref YOUR_PROJECT_REF
   supabase db push --include-seed
   ```

4. Get the project URL and the publishable (or legacy anon) key from the
   dashboard. Run from `apps/mobile`:

   ```sh
   flutter run \
     --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
   ```

   Omit either value for local-only operation. Do not commit project keys.

## Data and offline behavior

- Stage stars and grades merge by best score, both in the local cache and in
  PostgreSQL. Hearts, refill times and streaks are device-local. A failed push
  is retried on the next stage save or app start.
- The Daily resets at midnight UTC. The seed schedules three puzzles starting
  on the day it is applied. Add future dates in `daily_puzzles` using a stage
  name and seed, and don't edit published rows. Clients resolve these using
  the same Chapter 2 catalog. If no official puzzle is available, the date
  generates a local-only puzzle. Its attempt is stored on-device and never
  counted in community stats. A cached official puzzle can be answered offline;
  its attempt syncs on reconnect when Daily reloads. The first official attempt
  stored for a user and date wins. Correct means an exact outs count or a
  percentage answer within three percentage points.
- The leaderboard shows ranked stage points (one point per star; one to four
  points for grades C through S), then correct Daily solves as a tiebreaker.
  It publishes no IDs, names or emails. Views publish only the rank/score
  and Daily aggregates, while RLS protects raw progress and attempts.
  Scores and timings are client-reported and this is not an anti-cheat system.

## SQL smoke test

Run `supabase/tests/training.sql` against a **disposable local** Supabase
database with the migration and seed applied, using `psql -v ON_ERROR_STOP=1`.
It creates two test users in a transaction and rolls back its changes.
