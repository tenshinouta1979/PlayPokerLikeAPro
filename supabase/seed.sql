insert into public.daily_puzzles (puzzle_day, stage, seed)
select (now() at time zone 'UTC')::date + day_offset, stage, seed
from (values
  (0, 'ruleOfTwoAndFour', 1729),
  (1, 'comboDraws', 2917),
  (2, 'dirtyOuts', 3449)
) as schedule(day_offset, stage, seed)
on conflict (puzzle_day) do nothing;
