create table public.profiles (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.stage_progress (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  stage text not null,
  score smallint not null,
  primary key (user_id, stage),
  check (
    (stage in ('counting.mini', 'counting.half', 'counting.full') and score between 1 and 3)
    or (stage in ('equity.outs', 'equity.ruleOfTwoAndFour', 'equity.comboDraws', 'equity.dirtyOuts')
        and score between 0 and 3)
  )
);

create table public.daily_puzzles (
  puzzle_day date primary key,
  stage text not null check (stage in ('outs', 'ruleOfTwoAndFour', 'comboDraws', 'dirtyOuts')),
  seed integer not null check (seed >= 0)
);

create table public.daily_puzzle_attempts (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  puzzle_day date not null references public.daily_puzzles(puzzle_day),
  guess double precision not null check (guess between 0 and 100),
  correct boolean not null,
  elapsed_ms integer not null check (elapsed_ms between 0 and 3600000),
  primary key (user_id, puzzle_day)
);

alter table public.profiles enable row level security;
alter table public.stage_progress enable row level security;
alter table public.daily_puzzles enable row level security;
alter table public.daily_puzzle_attempts enable row level security;

create policy profiles_read_own on public.profiles
  for select to authenticated using ((select auth.uid()) = user_id);
create policy profiles_insert_own on public.profiles
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy stage_progress_read_own on public.stage_progress
  for select to authenticated using ((select auth.uid()) = user_id);
create policy stage_progress_insert_own on public.stage_progress
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy stage_progress_update_own on public.stage_progress
  for update to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy daily_puzzles_read on public.daily_puzzles
  for select to anon, authenticated using (true);
create policy daily_attempts_read_own on public.daily_puzzle_attempts
  for select to authenticated using ((select auth.uid()) = user_id);
create policy daily_attempts_insert_own on public.daily_puzzle_attempts
  for insert to authenticated with check (
    (select auth.uid()) = user_id and puzzle_day <= (now() at time zone 'UTC')::date
  );

revoke all on public.profiles, public.stage_progress, public.daily_puzzles,
  public.daily_puzzle_attempts from public, anon, authenticated;
grant select, insert on public.profiles, public.daily_puzzle_attempts to authenticated;
grant select, insert, update on public.stage_progress to authenticated;
grant select on public.daily_puzzles to anon, authenticated;

create function public.keep_best_stage_score() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.user_id <> old.user_id or new.stage <> old.stage then
    raise exception 'Cannot change stage progress identity';
  end if;
  new.score := greatest(new.score, old.score);
  return new;
end;
$$;
revoke all on function public.keep_best_stage_score() from public;
create trigger stage_progress_keep_best before update on public.stage_progress
  for each row execute function public.keep_best_stage_score();

-- Owner-executed views deliberately bypass row policies only for these aggregates.
create view public.daily_puzzle_stats with (security_barrier = true) as
select puzzle_day,
       100.0 * count(*) filter (where correct) / count(*) as correct_rate,
       avg(elapsed_ms) filter (where correct) as average_correct_ms
from public.daily_puzzle_attempts
group by puzzle_day;

create view public.leaderboard with (security_barrier = true) as
with scores as (
  select user_id, sum(case when stage like 'equity.%' then score + 1 else score end) as points
  from public.stage_progress group by user_id
), solves as (
  select user_id, count(*) as daily_solved
  from public.daily_puzzle_attempts where correct group by user_id
), totals as (
  select coalesce(points, 0) as points, coalesce(daily_solved, 0) as daily_solved
  from scores full join solves using (user_id)
)
select dense_rank() over (order by points desc, daily_solved desc) as rank, points, daily_solved
from totals;

revoke all on public.daily_puzzle_stats, public.leaderboard from public, anon, authenticated;
grant select on public.daily_puzzle_stats, public.leaderboard to anon, authenticated;
