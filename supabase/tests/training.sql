begin;

insert into auth.users (id)
values ('00000000-0000-0000-0000-000000000001'),
       ('00000000-0000-0000-0000-000000000002');

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', true);
insert into public.profiles default values;
insert into public.stage_progress (stage, score) values ('counting.mini', 3);
insert into public.stage_progress (stage, score) values ('counting.mini', 1)
  on conflict (user_id, stage) do update set score = excluded.score;
insert into public.stage_progress (stage, score) values ('hilo.oneDeck', 2);
insert into public.stage_progress (stage, score) values ('range.earlyOpen', 2);
insert into public.daily_puzzle_attempts (puzzle_day, guess, correct, elapsed_ms)
  values ((now() at time zone 'UTC')::date, 8, true, 10000);
insert into public.daily_puzzle_attempts (puzzle_day, guess, correct, elapsed_ms)
  values ((now() at time zone 'UTC')::date, 0, false, 100)
  on conflict (user_id, puzzle_day) do nothing;

do $$
begin
  if (select score from public.stage_progress where stage = 'counting.mini') is distinct from 3 then
    raise exception 'Stage score was overwritten by a lower score';
  end if;
  if (select score from public.stage_progress where stage = 'hilo.oneDeck') is distinct from 2 then
    raise exception 'Hi-Lo stars were not saved';
  end if;
  if (select score from public.stage_progress where stage = 'range.earlyOpen') is distinct from 2 then
    raise exception 'Range stars were not saved';
  end if;
  if (select guess from public.daily_puzzle_attempts) is distinct from 8 then
    raise exception 'Daily attempt was overwritten';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', true);
do $$
begin
  if exists (select 1 from public.profiles)
     or exists (select 1 from public.stage_progress)
     or exists (select 1 from public.daily_puzzle_attempts) then
    raise exception 'Authenticated user can read another user''s rows';
  end if;
  begin
    insert into public.stage_progress (user_id, stage, score)
      values ('00000000-0000-0000-0000-000000000001', 'counting.half', 3);
    raise exception 'Authenticated user can write another user''s rows';
  exception when insufficient_privilege then null;
  end;
  insert into public.daily_puzzle_attempts (puzzle_day, guess, correct, elapsed_ms)
    values ((now() at time zone 'UTC')::date, 0, false, 5000);
end $$;

set local role anon;
do $$
begin
  if not exists (select 1 from public.daily_puzzles
      where puzzle_day = (now() at time zone 'UTC')::date) then
    raise exception 'Public Daily seed not found';
  end if;
  if not exists (select 1 from public.daily_puzzle_stats
      where correct_rate = 50 and average_correct_ms = 10000) then
    raise exception 'Daily aggregation incorrect';
  end if;
  if not exists (select 1 from public.leaderboard
      where rank = 1 and points = 7 and daily_solved = 1) then
    raise exception 'Leaderboard aggregation incorrect';
  end if;
  if has_table_privilege('public.daily_puzzle_attempts', 'SELECT') then
    raise exception 'Public can read raw attempts';
  end if;
end $$;

select 'RLS, immutable attempts, best scores and public aggregates passed' as result;
rollback;
