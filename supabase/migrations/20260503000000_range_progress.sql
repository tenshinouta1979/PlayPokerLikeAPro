alter table public.stage_progress
  drop constraint stage_progress_check,
  add constraint stage_progress_check check (
    (stage in ('counting.mini', 'counting.half', 'counting.full') and score between 1 and 3)
    or (stage in ('equity.outs', 'equity.ruleOfTwoAndFour', 'equity.comboDraws', 'equity.dirtyOuts')
        and score between 0 and 3)
    or (stage in ('hilo.oneDeck', 'hilo.twoDecks', 'hilo.threeDecks', 'hilo.fourDecks')
        and score between 1 and 3)
    or (stage in ('range.earlyOpen', 'range.buttonOpen', 'range.smallBlindThreeBet', 'range.bigBlindCheckRaise')
        and score between 1 and 3)
  );
