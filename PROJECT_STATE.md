# PROJECT STATE — CFB Prop Model & Player Impact Page

Handoff doc for continuing this project in Claude Code. Captures what's built,
every decision made, known data quirks, and the ordered next steps.
Last updated: 2026-10-15.

---

## What this project is

Two connected systems for a college-football betting workflow, built on PFF
grades + prior-year stats + The Odds API:

1. **Prop projection models** — project passing / rushing / receiving yards &
   attempts per player per game, overlay on Odds API prop lines, surface edges.
2. **Player Impact page** — searchable HTML view (by team / position group /
   week's slate) showing PFF grades AND projected production. Backend first;
   UI to be designed later.

Both are views on ONE per-player-per-market projection table.

---

## Owner's modeling decisions (do not silently change these)

- **Heuristic, not regression.** Owner is wary of historicals given roster/
  coaching churn. Projection = rate × volume × opponent-adjustment, fully
  transparent and tunable. No fitted regression weights.
- **Five-factor team model tiers** (for the separate team spread/total model):
  Tier 1 = havoc, success rate, pts per opp (weight 1.0). Tier 2 = field
  position, explosiveness (weight 0.5). Applied to offense and defense.
- **Weeks 1–3 use TARP** (returning production); week 4+ uses current-season
  five-factor metrics. Auto-switched on CFBD week.
- **Prop projection method:** volume (prior-year per-game rate) × efficiency
  (prior-year yds/unit, regressed toward position mean) × opponent adj (PFF
  defensive grades: COV scales pass, RDEF scales rush). Game logs give variance.
- **Backtest scope decided:** all 6 prop markets, all FBS-vs-FBS games,
  **closing snapshot only** (sharpest lines, ~51k credits vs ~103k for two
  snapshots). Opening snapshot deferred — can add later for line-movement.

---

## Repo layout (what exists and is TESTED)

Everything is flat at the repo root — there is no `impact_backend/` or
`clean_data/` subfolder (earlier drafts of this doc described a nested
layout that never matched what actually got committed; corrected 2026-08-28).

```
config.py               model constants, market defs, API keys via env var (.env, gitignored)
data_load.py            loads PFF crosswalk + stats, normalizes names
project.py              projection engine (rate × volume × opponent)
odds.py                 live Odds API puller (spreads/totals + props)
build.py                orchestrator -> prop_edges.csv + impact.json  [TESTED --no-odds, real data]
build_player_tables.py  adapter: per-market *_clean.csv -> player_season_totals.csv /
                         player_game_logs.csv / player_prior_totals.csv /
                         player_current_totals.csv (gitignored, generated -- rerun after clean-file changes)
historical_pull.py      2025 historical props puller  [TESTED via dry-run]
team_map.csv            cfbd_name,odds_name overrides (3 entries so far)
2025_schedule.csv       CFBD 2025 schedule (download_1_.csv)
diagnose_names.py       one-off: compare schedule vs API team names
check_coverage.py       one-off: confirm event coverage per game
hist_raw/               (created at runtime) raw historical odds JSON, one file per game-snapshot
output/                 (created at runtime) prop_edges.csv + impact.json

clean_pff_stats.py       reusable dedup/cleaner for PFF exports
EDA_report.md            full findings
*_weekly_clean.csv       passing/rushing/receiving/defense game logs (deduped)
*_season_clean.csv       2025 season totals for all + blocking (the prior year for a 2026 run)
2024_*_season_clean.csv  2024 season totals (the prior year for the 2025 backtest)
2026_*_season_clean.csv  2026 season to date -- the weekly PFF drop; feeds
                         player_current_totals.csv and the prior/current blend
                         (README "Weekly PFF refresh")

(PFF crosswalk from earlier phase)
master_crosswalk.csv     2,547 player-position rows, enriched (off_/def_ prefixed grades+snaps)
master_players.csv       one row per player, same enriched schema
unique_teams.csv         137 distinct PFF team strings (for team_map building)
```

## PFF grade parsing (DONE — 12 positions, all clean)
QB 113, RB 180, WR 410, TE 175, C 102, OG 237, OT 99, CB 370, S 178, LB 183,
EDGE 250, DT 250 = 2,547 player-position rows.
- Offense parser: 18-field layout (parse_pff.py). Defense: 14-field (parse_pff_def.py).
- Defensive grade columns confirmed: DEF / RDEF / PRSH / COV (grades + snaps).

---

## KNOWN DATA QUIRKS (carry these forward)

1. **Receiving weekly truncated at week 14.** Passing goes to 15, rushing/
   defense to 16. Result: 73 high-volume WRs have season totals that exceed
   their weekly-sum (bowl/playoff catches missing from weekly). Rushing
   reconciles 100%, passing 539/541. For those 73 WRs, use season totals for
   rate means; weekly only for variance. OR re-pull receiving weekly through wk16.
2. **Receiving had 1,755 exact-duplicate rows** — already removed in
   receiving_weekly_clean.csv. Other files had none.
3. **A few OL source-data artifacts:** garbled name "Toimport" (Utah St OT),
   Cyrillic chars in "Kkot Bi Kim"/"Kolби Schutz" (UCLA/UConn), DJ Chester
   legitimately at both C and OT. Clean before name joins.
4. **Delaware players** show 0'0"/0 size (PFF incomplete data) — cosmetic.
5. **player_id is the reliable join key** across PFF files; names collide.
6. **ATS and over/under records in the power table are current-season now,
   but only because the TeamRankings pages are saved.** They used to come from
   `X2022_ATS_Percent` / `X2022_OU_Percent` in team_ratings_2025.csv, which
   despite that file's name really are the 2022 season -- a 2026 betting page
   quoting 2022 cover rates, which did mislead a week-3 write-up before it was
   caught. build_diversions_page_data now reads actionnet/input/trends
   (ats_trends.html / ou_trends.html, parsed by actionnet/teamrankings.py),
   ranks the percentages itself since those pages carry no rank column, and
   falls back to the 2022 columns when the pages are missing. The row relabels
   itself either way, so the page always says which vintage it is showing --
   check that label before quoting the number. Note the current-season sample
   is tiny in September (a 2-0 team shows as 100%, first nationally, tied with
   45 others), which is why the page prints the record next to the percentage.
   build_team_preview_data.py still reads the 2022 columns; nothing renders
   them today, but it would need the same treatment if that page comes back.
   The three pages are saved by hand and go stale one at a time, so the build
   now reports each page separately against PFF's games-played count: a page
   behind on a quarter of the slate or more is a [warn] naming that file, a
   handful behind is a [note] (those teams just played on a Thursday). A page
   can also arrive as a tab-delimited paste of the table saved as
   ats_trends.txt; it parses into the same columns, at the display precision
   rather than data-sort's, and the .html wins when both are sitting there.
7. **team_ratings_2025.csv is the frozen preseason board, not a live rating.**
   Despite the name it is a 2026 file, but it is a one-off snapshot and its SP /
   TAN columns never move. The workbook's '2026 PR' sheet is the live one and is
   refreshed weekly; by week 3 they disagreed on all 136 shared teams (Clemson
   12.8 vs 8.1, Western Kentucky -5.3 vs -13.3, Houston 8.2 vs 11.6), always in
   the direction of results. Reading the frozen file made the diversions an
   artifact: the model held a preseason opinion while the book priced two games,
   so the biggest "edges" landed on exactly the teams whose season had gone
   differently than expected. Measured on the 54 rated week-3 games, the old
   model's lean agreed with 2026 margin of victory 31% of the time, correlation
   -0.57 (-0.62 on ATS +/-). On the live rating that is -0.02 and 50%.
   build_team_ratings_2026.py writes team_ratings_<season>.csv from the
   workbook; pass it with --team-ratings. The five-factor rank_ columns come
   across as CFBData26, so the radars become current-season too. Run it every
   week the workbook is refreshed, or the page silently goes stale again.
8. **Team Total needs regressing early in the season.** It is each team's own
   points per game, so two games in it is a schedule artifact, not a rating:
   raw, it had Mississippi State at 45.9 and South Carolina at 41.2 and
   projected their game at 87.1 against a book total of 58.5.
   build_diversions_page_data.shrink_team_totals regresses it toward the slate
   mean by games played (w = n/(n+4), the same shrinkage the player projections
   use), which is on by default; --no-shrink-totals turns it off.
9. **The workbook's TeamID sheet had Arizona and Arizona State's ESPN names
   swapped.** an_metrics derives Mascot by stripping the school off the front of
   the ESPN name, so Arizona's row produced the mascot "State Sun Devils", which
   collides with Arizona State on the norm(Team + Mascot) key every page builder
   joins on: one school gets the other's ratings. an_metrics now detects an ESPN
   value that starts with a longer team name also present in the file, nulls the
   mascot and reports it; build_team_ratings_2026.py fills the blank from the old
   snapshot. Fix it in the workbook; nine other teams have no derivable mascot at
   all and are filled the same way.
10. **The date window is a weekend, so the board can carry games already played.**
    build_diversions_page_data filters on a date range, and on a Saturday morning
    that range still contains Thursday and Friday night. Week 3 2026 had Miami at
    Wake Forest on the board with an 8.7-point total "edge" in a game that had
    kicked off the night before, and it was picked before a web search caught it.
    Every game now carries a `started` flag; --drop-started removes them, and pick
    selection should always use it.
11. **PFF team grades are a per-season export.** team_pff_grades_<season>.csv,
    picked by config.team_grades_for(season) from TEAM_GRADES_BY_SEASON. The page
    builders take --season and resolve it; an unmapped season falls back to 2025
    so the backtest keeps reading what it was validated on. The 2026 file came
    from premium.pff.com/ncaa/teams/2026/REGPO -- note the page renders its table
    from an API call after load, so saving the HTML gets nothing; copy the table
    itself. Rank is computed here (grade_over descending), not taken from the page.
12. **Home-field edge is applied unconditionally, including at neutral sites.**
   build_diversions_page_data adds each team's HFACW to the home side of every
   game, and the Odds API feed names one team "home" even for a neutral-site
   game. Week 3 2026 has Kansas vs Arizona State at Wembley Stadium in London:
   the feed lists Arizona State as home, the book lists the game as Arizona
   State @ Kansas, and our predicted spread carries a home edge neither side
   actually has. The spread magnitude and both implied team totals are still
   right (the favorite is the favorite either way), so props built off implied
   totals are unaffected -- but any predicted-spread diversion for a
   neutral-site game is off by roughly one HFA, and the "home"/"away" labels
   on it may be backwards. No flag for this exists in the data; check the
   venue by hand before betting a neutral-site diversion.
13. **The volume floor is a season total, and is prorated to the sample on
   hand.** config.MIN_PRIOR_VOLUME (100 pass attempts / 30 carries / 20
   targets) was written when the only source was a completed prior year, so
   comparing a season total against it was the same as comparing a rate. Once
   the blend started carrying current-season-only players it stopped being
   true, and week 4 2026 was the week it bit: a first-year starter's whole
   sample is three games and nobody reaches 100 attempts in three games
   without throwing 33 a game, so eight of the fourteen-game FanDuel slate's
   starting quarterbacks had no projection at all -- Alabama's, Tennessee's,
   Florida's, Louisville's among them -- and the DFS pool could not field a
   quarterback for those teams. project.project_player_market now scales the
   floor by games/config.FLOOR_SEASON_GAMES, from
   config.MIN_RATE_FLOOR_GAMES (2) games up; a one-game sample stays held to
   the full season number, which is what keeps a 16-carry cameo out. Never
   scaled up, so a player carrying a prior year plus this one is unchanged.
   Effect on week 4: +98 prop market rows, 0 lost, and every pre-existing
   projection identical. test_volume_floor.py pins both halves.
14. **A player's team comes from this season's box scores first, not the
   preseason crosswalk.** master_crosswalk.csv is built before the season and
   has real gaps for transfers; the ourlads depth chart is only loaded when a
   caller passes --depth-chart, which none of the live page builds do. So the
   resolution chain was falling through to last year's school for 30 of 367
   week-4 prop rows, and a stale team is not a cosmetic label -- opponent,
   implied team total and the PFF matchup grades all key off it. Michael
   Hawkins Jr. was carrying Oklahoma's implied total against Georgia while
   actually starting for West Virginia against Oklahoma State, and Alberto
   Mendoza was back on Indiana's number, the case a backtest.py comment says
   was already fixed. data_load.current_team_by_player reads the weekly PFF
   drop (a transfer appears on his new team the first week he plays) and now
   sits at the front of the chain in backtest.py, build_props_page_data,
   build_dfs_page_data and build_impact_page_data. Watch the position
   spelling: that file says HB where the crosswalk says RB, and a set missing
   HB silently drops every running back (see
   data_load.TOTALS_SKILL_POSITIONS). Three week-4 rows flipped from a
   positive edge to a negative one once on the right team (Damari Alston
   +19.6% -> -29.8%, Gi'Bran Payne +11.6% -> -37.9%, Horatio Fields +1.9% ->
   -5.4%) -- those edges were artifacts of the wrong team's game context.
15. **The page-data JSONs cannot be rebuilt from a fresh clone.**
   player_season_totals.csv, player_current_totals.csv, player_prior_totals.csv
   and player_game_logs.csv are all gitignored -- they are generated locally by
   build_player_tables.py from the PFF drops. A committed props/dfs/impact
   JSON therefore records a state of those files that may no longer exist.
   Already bitten once: impact_2026wk4.json was committed with 1,169 cards and
   any rebuild gives 1,035, because it was built before that turn's final
   build_player_tables run. The rebuild is the correct one -- all 134 missing
   players have no 2026 PFF record and only 3 are on the depth chart, which is
   exactly what the roster filter is for. If a JSON needs to be reproducible,
   the tables it was built from have to be committed alongside it.

16. **The naive points check has been tested once and it inverted the
   totals selection.** Week 4's QA replaced four totals after a points-based
   expectation (each team's own scoring blended with what the opponent allows)
   disagreed with them. The four removed went 3-1 (+1.90u); the four kept went
   1-2-1 (-1.20u). The swap cost 3.10u. Removing Hawai'i/Wyoming was still
   right, and for a reason that had nothing to do with the check: its write-up
   carried a wrong points figure and the pick collapsed without it. But on the
   other three the naive measure was wrong every time and the residual was
   right every time. Across all eight the residual alone was 4-3-1. n is 8, so
   this proves nothing either way about the residual; what it does say is that
   the points check has no demonstrated right to veto, and it should not be
   used as one again until it has a record. Report both numbers, pick on the
   residual, and say when they disagree.
17. **A DFS salary sheet can carry two different players with the same name.**
   Week 5 2026 had an Austin Simmons at QB for Missouri at $9,600 and another
   at TE for Washington at $4,000. The DFS page joined salaries on normalised
   name alone and gave Missouri's starter the $4,000 tag -- a high-projection
   body at minimum salary, which the lineup generator would put in every
   lineup. pages/dfs_page.html now resolves the sheet's team abbreviations
   against our team names by majority vote over the unambiguous matches, then
   picks the row whose team is the player's; an unresolvable collision is left
   unsalaried and named in the status line. The same pass drops a player whose
   only name match belongs to someone on a team that is not on the slate
   (UMass's Jordan Washington was matching a Washington RB). Teams with a
   salaried player went 29 -> 28 on a 14-game slate, which is the check.

18. **Quote one definition per quantity, and recompute it before shipping.**
   The week 5 draft carried five spread "margin check" figures that had been
   computed two different ways: two from each team's point differential halved
   plus home field, three from the un-halved differential, and one row in a
   facts table had simply been copied from a different game. Three of the five
   were wrong by 3 to 7 points, and one of them was the basis of a claim that a
   pick had "the tightest agreement on this card" when the check in fact said
   the line was already right. The same pass caught Ohio State logged as 4-1
   when the grades file says 3-1, two carry shares that were wrong (Baugh 51.9%
   against a real 48.6%, Mohammed 71.6% against 63.5%), and six per-game
   averages that had been truncated rather than rounded. Nothing in the data
   was wrong; every one of these was introduced between reading the data and
   writing the sentence.
   `articles/build/recompute.py` and `articles/build/screen_props.py` now exist
   to close that gap. They rebuild the whole candidate table and the prop
   survivor list from the committed JSONs and print them; the card is checked
   against their output, not against memory. Two traps are written into
   recompute.py's docstring because both were hit while building it: the
   residual's predictor is the average defensive SUCCESS RATE rank, not the mean
   of all five factors (the latter gives r=-0.69 and a different top five), and
   a team's per-game scoring must use its OWN game count, which was 3, 4 or 5
   in week 5.

19. **A consensus line is not a bettable line.** The week 5 lines file had
   Marshall/James Madison at a total of 56.25, which is an average across books
   and a number nobody posts. A pick written at 56.2 cannot be graded against
   anything real. Write the pick at the nearest standard number that is no
   better than the consensus -- Under 56.0, not Under 56.5 -- and say in the
   write-up that the feed said 56.25.

20. **A second QA pass on an already-QA'd card still found two defects, so the
   pass is now a script.** `articles/build/qa_card.py --week N` runs seven
   checks over content.json and exits non-zero on any failure. What it caught
   after the week 5 card had already been checked once by hand and shipped:
   - Kent State's offensive Field Position rank is 126.5, a tie, and the card
     wrote "126th in Field Position" -- in a document whose own source note
     promises that a .5 rank is written "tied Nth". Eleven other ties on the
     same card were written correctly, which is why reading for it does not
     work and a scan does.
   - "a route grade of only 60.7, the weakest of any player on this card" was
     false: Mazeo Bennett Jr. grades 56.1. Both are on the card, but Bennett is
     an Under, so the comparison set for "weakest" was never the whole card.
     Superlatives have to be evaluated against the actual set, in code,
     the same as any other number.
   The checks: kickoffs are Saturday in Eastern and unstarted (one game reads
   Sunday in UTC); every tie uses the tied form; every grade traces to a team
   grade dict or the cited player's PFF row; book line, model, gap, residual and
   points check all match recompute.py to the digit; per-game figures round half
   UP (18.25 is 18.3 -- Python's own %.1f rounds half to even and gives 18.2,
   which is what first made these look like errors when they were not); every
   W-L token in a facts table is a record one of the two teams actually holds;
   each prop player's production matches the PFF files and he is level with his
   team's game count; the week 4 figures the card argues from agree with
   picks_log and PROJECT_STATE; and every pick has a picks_log row.
   Writing the checker produced four false positives of its own before it was
   right -- a grade pool keyed on a name the text did not contain, "Under 56.0
   and will be graded" parsed as a grade, signed spread lines compared against
   magnitudes, and last week's 3-1 grading record read as a team record. A QA
   script needs its own failures triaged as carefully as the card's.

21. **A superlative is a claim about a set, and the set is never the one memory
   reaches for.** A third pass over the week 5 card -- after two earlier passes
   and after the automated checker was already green on 170 numeric checks --
   found five more defects, every one of them a superlative:
   - "New Mexico's own tempo is 134th, the slowest on this card." Miami Ohio is
     136th and Bowling Green 135th, both on the same card.
   - "1.9 points is the thinnest cushion any spread on this card has." The
     Illinois lay has 0.2, and the same document says so two pages later.
   - "the model gap is the fourth largest on the board." Sixth on the board;
     fourth among the candidates that cleared the direction screen. The card
     had collapsed two different sets into one sentence.
   - "an 89.6 coverage grade, the best defensive number in this game." TCU's
     run defense grades 92.0.
   - and then, in the fix for that one, "the widest unit gap in this game" --
     also false, because tackling is 34.8 apart against coverage's 18.6. A
     correction written without running the comparison is just a new error.
   `qa_card.py` now carries a superlative registry: every sentence combining a
   superlative with a scope ("on this card", "on the board", "in this game",
   "in the country", "of any back") must match a registered key whose predicate
   computes the claim from the data, and an unregistered one is a failure. That
   forces a superlative to be either verified in code or rewritten. 241 checks
   on week 5, all passing. Three of the new predicates failed on first run from
   comparing a rounded figure against an unrounded max -- the predicate's own
   arithmetic needs the same care as the claim's.

22. **The board's `started` flag is frozen at build time.** It said False for a
   Friday-night game that had kicked off five hours earlier, because the board
   was built before it. It is not a live check and must not be used as one; the
   live test is the kickoff timestamp against the clock, which qa_card.py now
   does, printing hours-to-kickoff per pick. It also prints the age of the lines
   file and warns past six hours: a card built the day before is sound in its
   reasoning and stale in its numbers, and a near-pick'em or a 3.5 is exactly
   where that matters.

---

## Odds API — cost model (CRITICAL, don't burn the budget)

- Live odds: 1 credit × markets × regions × events.
- **Historical: 10 credits × markets × regions × events × snapshots** (10× live).
- Owner topped up to **100,000 credits this month; resets on the 1st.**
- Closing-only 2025 backtest: 858 FBS games × 6 markets × 10 = **~51,480 max**
  (actual less — empties/unposted props cost less). Dry-run confirmed.
- `historical_pull.py` safeguards: --dry-run (counts credits, spends nothing),
  per-game checkpointing to hist_raw/ (crash-safe resume, never re-spends),
  CREDIT_CEILING=100000 hard stop, CREDIT_FLOOR=2000 graceful halt, live meter.

## Name matching (SOLVED for week 1)
- Matcher normalizes accents (é→e) + uses team_map.csv + is orientation-
  agnostic (schedule and API disagree on home/away for neutral-site games).
- Week 1: 105/105 FBS games match after fixes. team_map.csv currently:
  App State→Appalachian State Mountaineers, Massachusetts→UMass Minutemen,
  San José State→San Jose State Spartans.
- Full season may surface a few more unmapped teams (teams not playing wk1,
  bowls). Add them to team_map.csv as `no event match` lines appear.

---

## IMMEDIATE NEXT STEPS (in order)

1. **Run week-1 historical pull** (owner does this; ~3k credits):
   `python3 historical_pull.py --schedule 2025_schedule.csv --season 2025 --week 1`
   Check hit rate (ls hist_raw/ | wc -l) and credit meter.
2. **Build the flattener** — turn hist_raw/*.json (nested snapshot JSON) into a
   clean per-player-per-market props table: game_id, player, market, book_line,
   over/under prices, consensus. Handle the snapshot wrapper structure.
3. **Join props to actual results** from *_weekly_clean.csv (the 2025 game
   logs) by player + week → each prop line gets its realized outcome.
4. **Backtest** — projection vs closing line vs actual. Metrics: hit rate on
   flagged edges, CLV, calibration by market. This tells us if the model has edge.
5. **Tune** OPP_ADJ_STRENGTH, SHRINKAGE_GAMES, MIN_PRIOR_VOLUME against results.
6. **Full-season pull** (~48k more credits) once week-1 validates coverage+model.
7. **Player Impact HTML page** — reads impact.json, searchable by team/pos/week.

## Housekeeping — DONE (2026-08-28)
- Moved API keys out of config.py / historical_pull.py into a gitignored
  `.env` (`.env.example` documents the two vars); no more hardcoded fallback
  values in source. **Still rotate both keys** (CFBD + Odds) if you haven't —
  they were committed in plaintext in this repo's initial commit on GitHub,
  which is more exposed than the original chat-thread leak.
- Reconciled the repo-layout docs to the actual flat layout (see above).
- `config.SEASON` was `2026` (stale/wrong); fixed to `2025` to match the
  data in this repo, and `build.py` now takes `--season` to override it
  per-run instead of requiring a code edit.
- Built `build_player_tables.py`, the adapter from the per-market
  `*_season_clean.csv` / `*_weekly_clean.csv` files to the generic
  `player_season_totals.csv` / `player_game_logs.csv` `data_load.py`
  expects, merging on `player_id` per quirk #5. `build.py --no-odds` now
  runs end-to-end against real 2025 data (3,040 projection rows, week 1).
- Fixed `data_load.load_team_map()`: it expected `team_map.csv` columns
  `pff_team,cfbd_team,odds_team`, but the file (and historical_pull.py's own
  loader) actually uses `cfbd_name,odds_name` — this was a hard crash on
  any `build.py` run. Now reads the real schema; PFF team strings still
  translate to themselves (identity norm) since there's no PFF-specific
  column in the file yet — a genuine PFF/CFBD name mismatch (beyond what
  team_map.csv already overrides for Odds<->CFBD) isn't handled. Worth
  revisiting if projection rows silently disappear for a team once live
  odds are wired in.
- Fixed `historical_pull.py`'s dry-run "cached" count, which was dead code
  (`if False`, always 0). It now reports snapshot files already on disk in
  `hist_raw/` (not scoped to the current run's games — dry-run still makes
  zero API calls, so it can't resolve event ids to check precisely).

23. **The totals residual was tested on 93 games and it is the worst signal
   available. Stop selecting on it.** Differencing the PFF points columns gives
   a verified final score for every game, not just the ones bet, so weeks 4 and
   5 yield 93 scored games against 15 graded picks. Scored on all of them:

       raw model gap        47-43   52.2%   -0.30u
       points check         50-40   55.6%   +6.00u
       residual             42-49   46.2%  -11.90u

   At the 3-to-5 point thresholds the card actually bets, the residual runs
   39-42% and loses money at every one. Its premise is sound -- the tilt is
   real, the slope has been negative every week and has steepened monotonically
   (-0.026, -0.069, -0.099, -0.099, -0.108) -- but removing the tilt removes
   signal with it. The likeliest reading is that the market over-adjusts for
   defensive quality rather than the model under-adjusting, so the model's
   "bias" is partly a real edge.
   This supersedes quirk 16, which drew the opposite conclusion from n=8.

24. **A signal that only picks Overs is not a signal.** The points check looked
   like the answer at 55.6%, until the base rate: blind Overs went 51-40 across
   the same 93 games, also 56.0%. The raw check runs +3.2 and is positive in 36
   of 44 games, so ranking on it unadjusted just finds the biggest Overs. Both
   measures are now de-meaned per slate before anything is ranked. De-meaned,
   the check drops to 54-59% depending on threshold, with p around 0.2 to 0.4.
   Every spread signal is likewise a coin flip: model gap 13-12 at threshold,
   points check 31-29. Nothing in this model has a demonstrated edge, and the
   card should say so rather than imply otherwise.

25. **Score-pairing recovers each team's own numbers exactly; it does NOT
   reliably recover who they played.** Differencing the grades file gives every
   team an unambiguous `(scored, allowed)` for the week, so a game total
   (`scored + allowed`) and a margin (`scored - allowed`) are exact for the team
   whose row they came from. Matching a team to its opponent by looking for the
   mirror pair is a different problem and it is frequently ambiguous: in the
   week 6 drop, 20 of the 110 teams that played had two or three candidate
   opponents: 20-17 and 27-24 were each the score of three different games that
   week, and 41-24 and 28-25 of two apiece. Greedy first-match pairing therefore
   produced "Texas 24 - James Madison 27", two teams that did not play each other
   (Texas lost 24-27 somewhere, James Madison won 27-24 somewhere else). The
   consequence for grading is nil as long as each pick is graded off the team
   it names -- that is what was done for week 6 -- but any backtest that joins
   a derived game to a betting line by the paired matchup can silently join the
   wrong game. Grade and backtest off single-team deltas, and treat a recovered
   matchup as a hypothesis unless the score pair is unique on the slate.

26. **PFF restates prior weeks, so a season-total delta is close to but not
   exactly one week's production.** The week 7 drop lowered a prior-week figure
   for 25 receivers, 29 backs, 1 quarterback and 34 defenders against the file
   it replaced -- Nate Branch 203 receiving yards down to 198, Will Wilson 175
   rushing down to 174, single pressures and tackles coming off elsewhere.
   Nobody's game count moved backwards and every player carried forward except
   one Army walk-on with a one-game, zero-tackle line, so the drop is sound; the
   restatements are re-charting, in the 1-to-6 unit range. The consequence for
   delta grading is that a downward restatement of the prior total inflates the
   computed week. Before grading a prop off a delta, check that the player's
   prior season total still matches what the pick was written against -- all
   five week 6 props did (690, 317, 524, 264, 274), so the deltas are exact, but
   a 5-yard restatement on a line won by 7 would be the difference between a
   win and a loss.

27. **Week 7 totals went 0-5 and the three Overs missed by 19, 25 and 20.5
   points. The agreement test does not fix opponent-blindness.** Selection now
   keeps only the games where the de-meaned model gap and the de-meaned points
   check agree, ranked by the weaker of the two, and week 7 was the first full
   card built that way. The totals went 0-5:

       Over  43.0  Wisconsin @ UCLA         24 points   -19.0
       Over  56.0  Miss State @ LSU         31 points   -25.0
       Over  51.5  Nebraska @ Oregon        31 points   -20.5
       Under 62.5  Okla State @ Houston     67 points    +4.5
       Under 56.5  Georgia Tech @ Va Tech   58 points    +1.5

   The two Unders lost by 4.5 and 1.5, which is noise. The three Overs are not
   noise: 64.5 points of combined miss across three games whose model numbers
   were 53.2, 63.6 and 59.6 against actual totals of 24, 31 and 31. Both
   measures agreed on all three, which is the whole point of the test, and both
   were wrong the same way.

   The common thread is the one quirk 23 named. Wisconsin/UCLA carried an
   average defensive Success Rate rank of 14.0, the strongest pair on the
   slate, and the card argued the Over anyway because the points check -- which
   pairs each offence against what the other side actually allows -- still read
   52.7. It read 52.7 because neither defence had yet faced an offence like the
   one across from it. Agreement between two measures that share the same blind
   spot is not independent confirmation, and that is what this card has been
   treating it as since week 6.

   What this does NOT establish: n=5, and one card cannot condemn a method.
   What it does establish is that the agreement test was sold as protection
   against exactly this failure and did not provide it. Before week 8's totals
   are selected, score the agreement test the way quirk 23 scored the residual
   -- on every game of weeks 6 and 7, not the five that were bet -- and check
   whether avg_def_success_rate_rank still predicts the miss. If it does, the
   honest move is to stop taking Overs in games between two top-30 defences
   regardless of what either measure says.

28. **The depth chart disagrees with the production screens on about half the
   board, and it is the better signal about next Saturday.** Week 8 put the
   seven prop survivors through an ourlads depth chart pulled the same day and
   three were not listed as starters: Kevin Roche Jr. listed 4th at tight end
   for Georgia Tech while leading the whole board in targets (35 in 6 games),
   Lee Beebe Jr. listed 2nd behind Turbo Richard -- the exact committee risk
   the week 6 card named in print before he went for 31 yards -- and Miles
   Coleman listed 2nd in the slot. All three came off, and the card shipped
   four props instead of five.
   The eight screens read PFF production, which is a record of what already
   happened. A depth chart is a claim about what is about to happen. When they
   disagree the depth chart wins, because the projection's whole premise is
   that the player keeps his role.
   Two bugs in check_card_conditions.py surfaced doing this and are fixed:
   it took `name.split()[-1]` as the surname, so "Kevin Roche Jr." matched on
   "Jr." and reported a 4th-string tight end as a 1st-string left guard; and
   when a surname matched several rows it silently kept whichever was listed
   first. It now matches the full name, falls back to surname-plus-initial,
   and reports an ambiguous match as a failure rather than choosing. A checker
   that quietly picks the wrong row is worse than no checker.

29. **qa_card.py decided rushing from a capital R.** `"Rushing" in pick` was
   how a prop was routed to the rushing or receiving PFF file, and week 8's
   picks are written "Over 34.5 rushing yards". Dawson Pendergrass was checked
   against his receiving line -- 30 yards, 8 targets -- instead of his 327
   rushing yards, and every figure in the write-up was reported missing. Now
   case-insensitive. Both qa_card.py and check_card_conditions.py also tolerate
   a card that omits a whole category, which week 8 is the first to do.

---

## Running record (through week 12, 2026, week 1 added late)

```
                 W- L- P   voids    units
week 1           4- 5- 0            -1.50
week 2           6- 9- 0            -4.10
week 3           7- 7- 1            -0.75
week 4           5- 7- 1     1      -3.06
week 5           7- 7- 0     1      -0.78
week 6           7- 7- 1            -0.70
week 7           6- 9- 0            -3.90
week 8           5- 4- 0            +0.60
week 9           6- 3- 1            +2.70
week 10          5- 5- 0            -0.50
week 11          3- 2- 1            +0.80
week 12          6- 4- 0            +1.60
---------------------------------------------------
1H spreads       1- 0- 0            +1.00
spreads         22-32- 3           -13.20
totals          13-18- 2            -6.80
props           31-19- 0     2      +9.41
---------------------------------------------------
season          67-69-5      2      -9.59
```

Week 8 is the first winning week of the season: 5-4 and +0.60 units. It is also
the first week with no totals on the card, which is worth stating plainly rather
than claiming as proof of anything at n=1.

Spreads went 3-2 for the third straight week at or above even, and are now
14-20-1. Props went 2-2. Totals sat out and the category is unchanged at
12-15-2.
## Week 8 result (graded from ESPN, 2026-10-31)

Graded off ESPN final scores and box scores because the PFF drop had not landed.
The week 9 team grades have since arrived and all nine games reconcile against
the PFF points delta exactly, both directions, so the spread grades are
confirmed. The four prop figures came from ESPN box scores and have since been checked
against the week 9 PFF drop: all four match to the yard. Week 8 is fully
confirmed from both sources.

32. **ESPN is a usable grading source on the night, and in one way a better
   one.** Week 8 was graded from ESPN finals and box scores before the PFF drop
   landed, and when the drop arrived all nine games and all four prop figures
   reconciled exactly. A card no longer has to wait a week: grade from ESPN,
   confirm against the delta when the drop arrives.
   ESPN is also the better source where a team plays twice between drops, which
   quirk 25 flagged and which bit here. Baylor played twice, so Dawson
   Pendergrass's PFF delta covers two games and cannot isolate the one that was
   bet; ESPN gives the Kansas game directly. The delta of 4 yards happens to
   equal the ESPN figure, meaning he gained nothing in the other game, but that
   was luck rather than method. Per-game box scores do not have this problem at
   all.

  spreads 3-2, +0.80u
    Virginia Tech +2.5    won 20-16 outright       WIN
    Buffalo -3.0          won 31-24                WIN
    Toledo -3.0           won 45-38                WIN
    Mississippi State +3.0 lost 15-23              LOSS
    Tennessee +2.5        lost 24-27               LOSS   (half a point short)

  props 2-2, -0.20u
    Eugene Wilson III Over 26.5    37 on 4 catches    WIN
    Caleb Hawkins Over 23.5        72 on 5 catches    WIN
    Rico Scott Under 55.5          156 on 6 catches   LOSS
    Dawson Pendergrass Over 34.5   4 on 4 carries     LOSS

Two of the losses are worth keeping.

30. **A high average depth of target cuts both ways, and the Rico Scott write-up
   argued only one of them.** The Under at 55.5 was taken on a 39.7 per-game
   average and a season long of 32, and the card reasoned that a 13.6-yard
   average depth of target meant he was being thrown at downfield without
   converting. He caught 6 for 156 with a 48-yard long. The same deep usage that
   produced a low per-game average is what produces a 156-yard game, and an
   Under on a boom-bust deep receiver is selling exactly that tail. The screens
   have no test for this: they check that production agrees with the side by
   20%, which it did. A receiving Under on a player whose average depth of
   target is above about 12 should be treated as a different animal from an
   Under on a possession receiver, and the card should either screen for it or
   say so.

31. **The depth chart confirms a role, not a workload.** Dawson Pendergrass was
   checked against the ourlads chart the morning of the game, came back RB1,
   and carried it four times after averaging 15.0 a game. The check that saved
   three picks this week (quirk 28) is a floor, not a guarantee: it catches a
   player who has lost his job and cannot see a game plan, an early deficit or
   a coach who simply used someone else. Volume props carry that risk whatever
   the chart says.
   Second instance, week 9: Traylon Ray was first string at WR-SL that morning,
   played the whole game and was targeted zero times after averaging 4.0 a game.
   The write-up had already named his volume as the thinnest of the five picks.
   Both failures of this kind have been low-volume receivers, which suggests the
   4-targets-a-game floor in screen 4 is doing less work than it looks: a player
   at 4.0 is one quiet game plan away from nothing at all.

33. **The aDOT screen was wrong and the Under screen is what replaced it.**
   After Rico Scott went for 156 against a 55.5 Under (quirk 30), the proposed
   fix was to exclude receiving Unders on players with a high average depth of
   target, on the theory that a deep threat carries the tail an Under sells.
   Checked against the graded props, it does not hold. The three receiving-yard
   Unders this season all lost, and their average depths of target were 7.0,
   5.9 and 13.8 -- two possession receivers and one deep threat -- while the
   Overs that won include 17.0, 15.5 and 12.1. High aDOT goes with winning
   Overs. The rule would have caught one of the three losers and nothing else.

   What separates them is direction:

       Overs     15-10 and two voids   +3.46u over 27 picks
       Unders     2-5                  -3.65u over  7 picks

   Props are -0.19u overall, so the Overs have carried a category the Unders
   sank. Screen 9 now drops yardage Unders by default, with --allow-unders to
   keep them.

   n=7 is thin and the card should say so, but the mechanism is not. Screen 2
   requires the player's own production to agree with the side by 20%. On an
   Over that says he has been beating the number, a claim about the player. On
   an Under it says he has been falling short of it, which the market reads as
   easily as we do. The payoffs are not symmetric either: an Over's downside
   stops at zero, an Under's is one long catch away from gone. The screens had
   been treating the two sides identically.

   Had screen 9 been in place all season the props would read 15-10 and two
   voids at +3.46u instead of 17-15 at -0.19u, and the season would be -9.04u
   rather than -12.69u. That is a counterfactual on seven picks, not a result.

34. **Screen 10, the aDOT rule, kept at the owner's instruction.** The evidence
   in quirk 33 was put to him and he asked for it anyway, which is his call to
   make: it is the narrower claim, it catches the one loss it was designed for
   (Rico Scott at 13.8), and on the season's record it removes no winning Over,
   so it costs nothing. A receiving Under now needs an average depth of target
   below --max-under-adot, default 12.0.
   It is scoped to fire only when --allow-unders lifts screen 9. Without that
   it would double-report: a high-aDOT Under would fail both screens and show
   up in the near-miss list as a two-screen failure, which hides which rule is
   actually deciding it and breaks the per-screen counters.
   test_prop_screens.py pins both screens, because neither could be seen
   working on a live board -- no receiving Under reached them on the week 8
   slate. The three Unders the card bet are the fixtures and the test asserts
   that screen 10 catches exactly one of the three, so nobody later reads it as
   having covered all of them. It found the double-reporting bug above on its
   first run.

35. **The diversions page rounds a half-rank up for display and the card copied
   it.** Four of the ten SP+ ranks quoted on the week 9 card were ties, and
   three were written with the wrong number because the page shows 53.5 as
   "#54": Notre Dame 3.5 written as 4th, Wake Forest 25.5 as 26th, Virginia
   53.5 as 54th. The tie checker caught all three, and only because it compares
   against the raw JSON rather than the rendered page. Read ranks from
   diversions_2026wk<N>.json, not from the screenshot, and expect roughly one
   SP+ rank in three to be a half.

## Week 9 card (graded: 6-3-1, +2.70u)

Ten picks: five spreads, five props, no totals for the second week running.
All 139 QA checks pass.

The spreads are a better board than week 8. The strongest agreement is 10.2
points against 4.9 last week, 20 of 45 games had the two measures agreeing, and
all five positions take points rather than lay them, so the ATS exclusion could
not trigger.

Props came from 321 priced rows, 22 survivors, five picked. All five are Overs,
which screens 9 and 10 now guarantee, and all five are listed first string.

Conditions were checked 15 hours out. Nine venues are fine; Fresno State has
light rain at 79 percent with almost no wind, which was folded into that pick's
write-up as supporting rather than hidden -- rain costs the passing offence more
than the defence, and Fresno is the side taking points and the side that
defends.

36. **ourlads changed its name format and the depth-chart check failed closed.**
   From week 9 the chart serves "Hawkins, Caleb" where it served "Caleb Hawkins",
   and every lookup returned NOT ON THE CHART -- eight of eight on the first run.
   It failed safe, unlike the week 8 suffix bug, but it would have emptied the
   prop card. normalize_name now handles both orders, and
   test_depth_chart_names.py pins both formats plus the suffix cases so a third
   change is caught by a test rather than on a Saturday morning.

## Week 9 result (graded from ESPN, 2026-11-07)

6-3-1 and +2.70 units, the best week of the season and the second winning week
in a row. Both were cards with no totals on them.

All nine settled games were re-checked against the week 10 PFF delta and
reconcile exactly, except Arizona, which played twice in the window so its
delta spans two games; Texas Tech's side of that game confirms it.

  spreads 2-2-1, -0.20u
    Fresno State +6.0     won 38-22 outright      WIN
    Navy +30.5            lost 13-35              WIN
    Kansas State +3.0     lost 24-27              PUSH, on the number
    Colorado State +7.5   lost 14-31              LOSS
    Virginia +12.5        lost  7-51              LOSS

  props 4-1, +2.90u
    Caleb Hawkins Over 22.5     81 rec yds   (plus 194 rushing)
    Hunter Tipton Over 34.5     86 rec yds
    Emmett Mosley V Over 34.5   98 rec yds
    J'Koby Williams Over 64.5  175 rush yds

Traylon Ray Over 29.5 was settled by the week 10 player drop: his game count
went 7 to 8, so he PLAYED, and his season targets and yards did not move at
all. Zero targets. Graded a LOSS. This is the one thing ESPN grading cannot do
that the PFF delta can -- the box score lists only players with stats, so "no
catch" and "no appearance" look identical there, and they are a loss and a void
respectively. When a prop player is missing from a box score, wait for the drop.

37. **Props have turned, and the screens are the reason.** They were -0.19u
   through week 8 and are +3.81u through week 9, 21-15 with two voids. Screens
   9 and 10 went in before the week 9 card and that card's props went 4-0. One
   week is not evidence, but the direction matches what quirk 33 predicted:
   the category's losses were concentrated in Unders, and the Unders are gone.
   Spreads remain the hole at -8.20u. Totals have not been bet for two weeks.

## Week 10 card (built, ungraded)

Ten picks: five spreads, five props, no totals for the third week running. All
141 QA checks pass.

The spread board is the widest agreement of the season: 31 of 48 games had the
two measures on the same side. Four picks take points and one lays them
(Arizona State -3.5); the exclusion was checked and Colorado are 2-5-1 against
the number, so it does not apply.

Props: 350 priced rows, 19 survivors, eight depth-checked, six clean, five
picked. Two came off on the chart -- one receiver listed second, and Asaad
Waseem listed second behind Xavier Townsend, who is himself on the survivor
list.

38. **Two checker upgrades, both from false positives this week.** The tie
   checker was flagging a legitimate whole-number rank whenever some other
   figure in the same game ended in .5 -- UCF's coverage rank of 112 against
   Kansas's defensive Field Position of 112.5. It only knew about five-factor
   and SP+/tempo ranks, not the PFF grade ranks the card quotes constantly, so
   those are now in its set of known-exact values. The superlative registry
   gained two computed entries rather than the claims being watered down: the
   highest total on the 48-game slate, and the top-ranked offence in the
   country by grade. Both are checked against the data, not asserted.

39. **requests is not installed in a fresh container.** pull_depth_charts.py
   needs it and failed silently enough to look like eight depth-chart pulls
   succeeding with zero rows. Worse, pip installs to python3.13 while the
   scripts run on python3.11, so `pip install requests` appears to work and
   changes nothing. Install it with `/usr/local/bin/python3 -m pip install
   requests`. This belongs in a setup script.

40. **No em dashes, no self-referential prose. This is standing, not per-week.**
   It was given as an instruction in week 6 and had to be given again in week
   10, by which point the week 10 card carried eight em dashes and five
   sentences in which the document talked about itself ("the card is not
   claiming otherwise", "the card should say so", "the honest weakness").
   Both drift back in because they are natural to draft in. Check before every
   build, not after the owner asks:

       python3 - <<'EOF'
       import json, re
       c = json.load(open('articles/build/content.json'))
       blob = json.dumps(c, ensure_ascii=False)
       for p in ('\u2014', '\u2013', '--', r'the card (is|should|does)',
                 r'\bhonest\b', r'worth noting', r'\bI\b', r'\bwe\b'):
           n = len(re.findall(p, blob, re.I))
           print(f'{p!r:28} {n}')
       EOF

   An em dash is almost always a colon, a full stop or a "because" that was
   not chosen. Self-referential prose is a tell that the sentence is about the
   writing rather than the game: say the thing instead of announcing that the
   card is saying it.

41. **"top-ranked" was not in the superlative vocabulary.** Rewording Miami's
   claim out of "weakest" and into "softest" silently took it out of the
   registry's reach, and the run reported only that a registered claim no
   longer appeared. A true claim that stops being checked is the quiet version
   of the failure quirk 21 exists to prevent. SUP now also covers softest,
   top-ranked, first in the country, deepest and thickest. Adding them
   immediately caught "18.6, the deepest profile on this card", which was
   unregistrable by design.

42. **Week 10 broke the two-week winning streak at 5-5 and -0.50 units, and
   the split was the same one the season keeps showing.** Spreads went 2-3 and
   are now 18-25-2 at -9.50, the category that has lost money in every month
   of the season. Props went 3-2 and are now 24-18 at +3.51, which is the
   third straight winning week for the category since the screens went in.
   Totals sat out for the third straight week.

   The two losing props are both instances of the pattern quirk 28 and 31
   describe, not new failures. AJ Newberry was carried at 4.5 targets a game
   and a 1.8 average depth of target, and he caught the one ball thrown to him
   for 4 yards while taking 9 carries for 41. Nik McMillan caught 6 for 31 on
   a 45.5 line. Both are low-volume receivers whose role was confirmed and
   whose workload was not, which is now the fourth and fifth instance. The
   three winners were all high-volume: Gilbert 9 for 98 and two scores,
   Miller 5 for 64, Wright 2 for 39 at 19.5 a catch.

   The 4-targets-a-game floor in screen 4 is the screen those two cleared and
   should not have. Newberry at 4.5 and McMillan both sit a few tenths over a
   line drawn at 4.0. Five instances is enough to say the floor is in the
   wrong place, not enough to say where it belongs; the honest reading is that
   a receiving Over wants volume well clear of the floor, not a hair past it.

43. **All ten week 10 picks were graded from ESPN and all five spread games
   then reconciled against the week 11 PFF points delta exactly, both
   directions.** Kansas State allowing 66 looked like a restatement artifact
   and was not: Oklahoma State really did score 66. This is the third week
   running that ESPN on the night and the PFF delta a week later have agreed
   to the point, which is what quirk 32 claimed and now has a third
   confirmation.

44. **ESPN and PFF disagreed on a prop figure for the first time, by one
   yard.** Micah Gilbert's week 10 receiving line reads 98 yards on ESPN and
   97 in the week 11 PFF delta. The other four week 10 props match to the
   yard, and so has every prop figure checked across weeks 8, 9 and 10 until
   now. The pick was Over 31.5, so nothing about the grade turns on it, but
   quirk 32's claim is now "agree to the yard except once in eighteen", not
   "always agree". A one-yard gap is a lateral or a stat correction, not a
   source problem. If a future prop ever lands inside a yard of its line,
   grade it from the PFF delta and say which source was used.

45. **win_totals renders without an odds table, and the retry advice was
   right the first time.** I wrote a "correction" to this saying the page had
   simply stopped being produced and there was never a thin page to retry
   into. That was wrong, and wrong in a way worth recording: I checked for
   `win_totals.html` in each week folder, found none for weeks 8 to 10, and
   stopped there. The files were sitting next to the ones I listed as
   `win_totals.html.rejected`, which is the validator doing exactly its job.

   The page is fetched every week and renders, but table-less. The size tell
   is unambiguous once you look at it: weeks 1, 6 and 7 came down at 945, 880
   and 862 KB and parsed to 138 rows each, and weeks 8 through 11 came down at
   424, 409, 409 and 409 KB and parsed to 0. Vegas Insider stopped publishing
   the market around week 8 and left the page up.

   Two lessons, and the second is the one that cost something. A directory
   listing filtered to the name you expect will confirm whatever you already
   think; `ls win_totals*` would have shown the truth immediately. And a
   "correction" issued on one glance at one glob is worse than the claim it
   replaced, because it carries the authority of a second look without having
   taken one.

   The decision to drop win totals from the weekly pull stands and is better
   supported than before: four consecutive table-less renders at a consistent
   409 KB is a market that is gone, not a flaky fetch. Retrying it is futile,
   which is what `--skip` is for. Dropping it costs nothing downstream:
   `refresh_futures.py` merges only the pages it finds and warns on the rest,
   `--validate` globs `*.html` so a `.rejected` file is correctly invisible to
   it and it exits 0 at 10/10, and nothing in the model computes with the
   `Win_<Book>_*` columns. The model's own `Win Total` column is computed
   internally, the futures merge never touches it, and that is the one
   `build_team_preview_data.py` reads. The card has never cited a win total.

   `dump_futures_html.py` gained `--skip`, applied after `--only`, which
   reports unknown keys and returns cleanly when the skip empties the list. A
   `--dry-run` also no longer creates the output folder, which was leaving an
   empty `futures_html/weekN` that reads later as a pull producing nothing.

   The part that is still a trap: those 20 `Win_*` columns hold week 7 prices
   under names that carry no date, and nothing in the file says so. A stale
   price that looks live is quirk 21's failure in a different costume. Stamp
   or drop them before anything reads them as current.

46. **The week 11 board was first built on the frozen preseason ratings, and
   every spread pick was wrong because of it.** `build_diversions_page_data.py`
   and `build_props_page_data.py` both hardcode
   `--team-ratings default="team_ratings_2025.csv"`, and `--season 2026` does
   not change it. Passing `--season` and assuming the ratings follow is the
   trap. They do not.

   Quirk 7 already says exactly this and ends with "pass it with
   --team-ratings". I did not, so the first candidate list came off the frozen
   preseason board that quirk 7 measures at -0.57 correlation with actual
   margin. The two lists share almost nothing:

   | frozen board | live ratings |
   | --- | --- |
   | Rutgers +15.0 | Mississippi State +2.5 |
   | Kansas State +13.5 | Kansas State +13.5 |
   | Maryland +8.5 | NC State +3.0 |
   | Vanderbilt +14.0 | Colorado State +9.5 |
   | Georgia Tech +15.5 | Fresno State +9.5 |

   Four of five picks were artifacts. The tell was two teams carrying
   identical SP+ and TAN with different ranks, which is a shape the live file
   does not produce. Check two unrelated teams' ratings against
   `team_ratings_2026.csv` before trusting a board, and pass `--team-ratings
   team_ratings_2026.csv` to both builders every week.

47. **The venue lookup matched on a bare prefix and reported the wrong
   stadium's weather.** `check_card_conditions.py` picked its venue key with
   `home.startswith(k) or k in home`, so "Texas" matched "Texas State
   Bobcats" and the San Marcos kickoff was reported from Austin, 30 miles
   away, with an "ok". A confident wrong forecast is worse than a missing one,
   and it is the same class as quirk 9 and the name-suffix bug: a loose match
   that returns an answer instead of nothing.

   A school name can continue past a shorter school name (Texas / Texas State,
   Washington / Washington State, Oregon / Oregon State, Miami / Miami (OH)).
   `venue_key_matches` now accepts a prefix only when what follows is the
   mascot rather than another school-name word, against a
   `SCHOOL_CONTINUATIONS` set. `test_venue_match.py` pins 17 cases including
   every collision on this slate. Six venues and six ourlads slugs were added
   at the same time.

48. **Nothing in the pipeline knows whether a team's quarterback is playing,
   and on week 11 that was worth two picks and nearly a third.** The user asked
   whether Mississippi State's starter was hurt. He is: Kamario Taylor started
   six games, threw for 1448 yards and 17 touchdowns at a 71.2 grade, has not
   appeared since October 17, and is not on the ourlads chart at all. Every
   number the card quoted for Mississippi State averaged his games with the
   three since.

   The check that finds this, and that should now run every week: for each team
   on the card, take the quarterback with the most dropbacks and compare his
   game count with his team's. Five of this week's ten teams had a gap of
   three. Differencing the passing file across drops then separates the two
   cases, and they are different:

   | team | leader | missed | last three windows |
   | --- | --- | --- | --- |
   | Mississippi State | Kamario Taylor | 3 | out, out, out |
   | Kansas State | Avery Johnson | 3 | out, out, out |
   | Washington State | Caden Pinnick | 3 | out, out, out |
   | Syracuse | Steve Angeli | 3 | played, played, played |
   | Colorado State | Hauss Hejny | 3 | played, played, played |

   Angeli and Hejny missed time earlier and are back. The ourlads chart does
   not settle it on its own: it still lists Johnson and Pinnick first despite
   three missed games each, which is quirk 28 again, a chart confirming a role
   rather than availability. The snap counts are the harder evidence.

   What it changed. Kansas State +13.5 came off: run on each side's last three
   games the cover margin falls from +9.8 to +2.7, and the write-up's case was
   "Kansas State score 31.3 a game", a rate Johnson produced, against 23.0
   since. Mississippi State +2.5 stayed, and the arithmetic corrected the
   instinct that it should not: their scoring fell from 39.0 to 13.7, but
   Auburn have scored 19.3 and allowed 35.3 over the same three games, so the
   points check on recent form is wider for Mississippi State (4.2) than the
   season version (2.8). A quarterback being out is a reason to recheck a pick,
   not a reason to drop it.

   The same conditioning has to be applied to props, where it cuts both ways
   and the season rate hides it completely:

   - Umari Hatcher came off. His 107.1 a game is carried by 152, 126 and 224
     in the three games Steve Angeli missed. With Angeli playing he has gone
     58, 103, 65 and 12, which is 59.5 a game and one game in four over a 71.5
     line.
   - Jaron Tibbs stayed and the case got better. Without Avery Johnson he has
     gone 57, 54 and 42, clearing 29.5 all three times; with Johnson he went
     114, 6, 33 and 67. The replacement has not cost him anything.
   - Ed Small was unaffected. Jaden Craig has played all nine.

   This is the same failure mode as quirk 42 in a new place. A season average
   is only a rate if the thing generating it stayed the same, and a
   quarterback change is the largest way it does not. Screen every prop on who
   was throwing before trusting the per-game number, and recheck every spread
   whose team has a quarterback gap.

49. **The quarterback screen got every premise right and three of four calls
   wrong.** Week 11's results are the first test of quirk 48 and they do not
   support the inference drawn from it. The availability findings were all
   correct: Kamario Taylor did not play, Avery Johnson did not play, Caden
   Pinnick did not play. What followed from them did not hold.

   | pick | screen said | result |
   | --- | --- | --- |
   | Kansas State +13.5 | dropped, QB out | lost by 10, would have covered +13.5 |
   | Umari Hatcher Over 71.5 | dropped, big games came with the backup | 81 yards, would have won |
   | Mississippi State +2.5 | flagged, kept on recent-form arithmetic | lost 9-41 |
   | Colorado State +9.5 | opponent's QB out, read as helping | lost 7-73 |

   The one the screen got right was Mississippi State, and that is the one I
   overrode. Taylor was out, they scored 9, and the "Auburn have fallen
   further" reasoning that kept the pick was wrong by 32 points. Auburn scored
   41.

   Colorado State is the clearest refutation. Washington State were without
   Caden Pinnick, which the write-up treated as a point in Colorado State's
   favour. Owen Eshelman went 13 of 14 and Washington State scored 73, the
   highest total any team has put up against a card pick this season.

   Kansas State exposes an inconsistency in my own reasoning rather than a bad
   premise. I kept Jaron Tibbs on the grounds that the quarterback change had
   not hurt him, and dropped the Kansas State spread on the grounds that the
   same change had hurt the team. Both claims were about one team and one
   change. Tibbs went for 115 yards from Dillon Duff, a fourth-string name who
   was not on the ourlads chart at all, and Kansas State covered. The receiver
   case was right and the team case was a different conclusion from the same
   fact, taken without evidence.

   What to keep and what to drop. Keep the availability check: knowing who is
   actually playing is real information and the snap-count method found it
   correctly three times out of three where the depth chart did not. Drop the
   inference that a team without its starter scores at its backup's rate, and
   drop the symmetric one that an opponent without its starter is easier. Four
   instances is thin, but all four ran against it, and three of them were
   large. Until there is a scored sample, a quarterback gap is a reason to
   read a pick's numbers more carefully, not a reason to move the pick.

   Week 11 finished 3-2-1 and +0.80 units, the third winning week of the
   season, and it would have been 5-2-1 had neither removal been made. Props
   are now 26-18 at +5.51 and have won five weeks running. Spreads fell to
   19-27-3 at -10.70.

50. **An apostrophe in a team name silently blinded the tie checker.**
   `grade_rank_lookup` matched the board's team name against the grade file
   with `name.startswith(key) or key.startswith(name)` on the raw strings. The
   board calls Hawaii "Hawai'i" and the grade file calls it "Hawaii", so no
   key matched, the function returned an empty set, and that team's PFF grade
   ranks were absent from the tie checker's `exact` set. The visible symptom
   was a false positive: Hawaii's run-defence rank of 118, a whole number, was
   reported as a tie because Nevada's Field Position in the same game is
   118.5. The invisible symptom is the one that matters, since a missing
   `exact` set also lets a real tie through unflagged. Both sides are now
   normalized to lowercase alphanumerics before comparing. This is the fourth
   instance of the same shape after quirks 9, 36 and 47: a loose name match
   that returns a confident wrong answer rather than nothing.

   `qa_card.py` also rounded the book line to one decimal before comparing,
   so a genuine quarter-point line could never match. Georgia State at
   Marshall is -2.75 and the checker demanded "2.8", which would have meant
   misstating the book to satisfy the check. It now accepts the exact value or
   the rounded one.

51. **Week 12 card: five spreads, five props, and the quarterback finding is
   reported rather than acted on.** Four picks carry a starter who has missed
   time: Georgia State's Cameran Brown and Pittsburgh's Mason Heintschel have
   each sat three games, Colorado's Isaac Wilson and Oregon State's Braden
   Atkinson missed last week. Per quirk 49 each is stated in the pick's own
   table and none was removed, because removing on that basis in week 11 took
   out two winners.

   The distribution screen from week 11 ran again and removed two of the seven
   survivors: Jayvan Boggs at 4.2 targets a game and DJ Epps at 4.5 with a
   median below his line. Umari Hatcher is back at a line of 64.5, seven lower
   than the 71.5 he was wrongly dropped from last week and then beat.

   One depth-chart warning stands and is disclosed rather than cleared. Eric
   Olsen is listed second at tight end behind DeCorion Temple, but Oregon
   State play two tight ends and Olsen leads him 54 targets to 42, 497 yards
   to 337 and five touchdowns to two. This is the inverse of quirk 28: there
   the chart confirmed a role the workload did not support, here the chart
   understates a workload the season file documents.

52. **Week 1's three picks were written before the log existed and were added
   in week 12.** They were never entered at the time, which is why the record
   began at week 2 and the by-week spreadsheet opened there. They are now in,
   and the season reads 58-62-5 with two voids at -10.89 rather than 57-60-5
   at -9.69.

   The grading: Alabama -16.5 in the first half against East Carolina won, the
   Tide leading 38-7 at the break. Clemson +10.5 at LSU lost by 41. North
   Texas at Indiana Under 57.5 lost, the game going 68.

   Two things about them are worth keeping rather than just the result. The
   first-half spread is a market nothing in this project prices, so it carries
   its own `1h_spread` category and an empty model_number rather than being
   filed under `spread` with a number that does not describe it.

   The second is the more useful one. The week 1 board had all three games and
   had no edge on any of them, and on the one where it had a loud opinion it
   was on the other side. It projected North Texas at Indiana at 69.1 against
   a book total of 55.5, which is the Over by 13.6, and the game went 68. On
   Clemson at LSU it matched the book exactly at 10.0. On East Carolina at
   Alabama it had the Tide by 23.5 against a book line of 28, so it was on
   East Carolina's side of the full game. Three narrative picks, one of them
   taken directly against a model call that proved right.

53. **The rest of week 1 landed, and the model's two best total calls of the
   week both lost.** Six more picks were added, taking week 1 to nine and 4-5
   at -1.50. Mendoza over 204.5 passing yards won at 237, Arkansas-Pine Bluff
   +54.5 won with Missouri winning by 40, and the Hawaii/UNLV Under 56.5 won
   at 27. Illinois/UAB Under 54.5 lost at 65, Kent State +35.5 lost by 57, and
   the Kent State/South Carolina Under 54 lost at 57.

   The totals pattern is the thing to keep, because it is quirk 23 showing up
   on the very first weekend and nobody reading it at the time:

   | game | book | model | edge | result |
   | --- | --- | --- | --- | --- |
   | Kent State at South Carolina | 54.0 | 39.2 | Under by 14.8 | lost, 57 |
   | North Texas at Indiana | 55.5 | 69.1 | Over by 13.6 | Under taken against it, lost |
   | UAB at Illinois | 54.5 | 48.5 | Under by 6.0 | lost, 65 |
   | UNLV at Hawaii | 56.5 | 56.1 | none, 0.4 | won, 27 |

   The three games where the model had a double-digit or mid-single-digit
   opinion all went against the bet, including the one where the bet agreed
   with it by 14.8 points. The only winner was the game where the model had
   nothing to say and the case was weather. Week 1 is n=4 and proves nothing on
   its own, but totals finished the season 13-18-2 at -6.80 and were retired
   after week 7, so the first weekend was already showing the shape.

   Three picks carry no model number and the reasons differ: the Alabama first
   half because the market is not priced, the Mendoza passing prop for the same
   reason, and Arkansas-Pine Bluff because the opponent is FCS and unrated.

54. **The article series tracks its own record and it is not this log.** The
   week 1 piece opens with "Current Record from Article Picks: 6-8, -2.1
   Units" before any week 1 pick is made, and refers to a Stanford scoop and
   score as the week's crusher. That is a week 0 slate of fourteen picks that
   has never been entered here. Until those are added, or the two streams are
   explicitly separated, the article's running record and `picks_log.csv` will
   disagree by that amount and neither is wrong.

55. **Totals return in week 12 after five weeks out, with a third test the
   earlier ones never had to pass.** The category is 13-18-2 and down 6.80,
   was retired after week 7 went 0-5, and quirk 27 records why: the two
   selection measures share a blind spot, so their agreement is not
   independent confirmation. The third measure added here is the one that has
   been working on props, the same points check run on each side's last four
   games rather than the season.

   It is a real filter rather than a formality. Twelve candidates cleared the
   de-meaned agreement rule and five of the top six were contradicted by
   recent scoring:

   | candidate | model | last-4 points | verdict |
   | --- | --- | --- | --- |
   | Houston at West Virginia Under 71.25 | 60.3 | 64.1 | holds |
   | Memphis at Navy Under 67.50 | 59.0 | 71.5 | flipped |
   | Ohio State at Nebraska Over 41.50 | 57.2 | 40.5 | flipped |
   | South Florida at Florida Atlantic Under 64.00 | 53.9 | 67.2 | flipped |
   | Washington State at Texas State Under 62.50 | 55.7 | 63.5 | flipped |
   | North Carolina at Virginia Over 42.25 | 47.4 | 49.4 | holds |

   Ohio State at Nebraska is the one to watch. The model had it 15.7 points
   over the book, the largest total gap on the board, and Nebraska have scored
   31, 27, 37 and 31 in their last four. That is the exact shape of the week 7
   Overs that missed by 19, 25 and 20.5.

   Two more were dropped for reasons the filter alone would not catch.
   Pittsburgh at Louisville Over 50.5 cleared all three but by only 2.1 on the
   recent number, with Pittsburgh's starting quarterback out three games, and
   it would have put a second pick on a game the card already has a spread on.
   Northwestern at Minnesota Over 41.5 cleared on season numbers at 46.1, but
   Aidan Chiles has not played in two games and Northwestern scored 10 and 19
   in them; conditioned on that the game projects to 41.25 against a 41.5
   line, which is a coin flip with vig rather than a pick.

   A first mistake worth recording: the first version of this screen compared
   each team's recent **combined game totals**, which is contaminated by
   opponent scoring. It passed Northwestern at Minnesota at 46.1 because
   Ohio State and Iowa hung points on them. Measuring each side's own points
   for and against is the correct form and is what the card uses.

   The checker's Residual row requirement was dropped, for the same reason the
   Gap row went: quirk 23 retired it as a selection signal and it names a
   quantity the reader cannot act on.

56. **The recent-form screen is biased by opponent quality, and catching it
   cost the week's best-looking Under.** Quirk 55 added a third test for
   totals: the points check run on each side's last four games. Asking "any
   Unders?" exposed the flaw in it.

   Maryland at USC Under 57.0 showed the largest recent margin of any Under on
   the board, projecting 48.1 against a line of 57.0. USC have scored 20.2 a
   game over their last four against a season figure of 30.5, and their
   quarterback has played all ten games, so it was not a personnel change.
   It was the schedule. Those four opponents rank 25th, 3rd, 15th and 10th in
   defensive grade and allow 18.8, 17.1, 18.4 and 12.5 points a game. Maryland
   rank 83rd and allow 30.3. The 20.2 says nothing about Saturday.

   The same check then disqualified the pick the card was already carrying.
   Houston at West Virginia Under 71.25 had the strongest agreement number on
   the board at 8.83 and a recent projection of 64.1, seven under the line.
   But Houston produced 27.8 a game against defences averaging rank 81 and
   West Virginia 32.8 against rank 45, and on Saturday they face defences
   ranked 137th and 110th. Scored against comparable opposition the projection
   is 71.0 against a line of 71.25, which is a coin flip with vig. It came off.

   Run the other way the same adjustment strengthened the one pick that
   survived. North Carolina have scored 30, 35 and 38 in the three games
   against defences ranked 57th or worse, which is 34.3 a game against a
   season figure of 24.8, and Virginia's defence ranks 77th. Adjusted, North
   Carolina at Virginia projects 61.0 against a line of 42.25, well above the
   unadjusted 49.4.

   So the week 12 card carries one total, not two. The rule to keep: a
   last-four points average is only usable once the defences behind it are
   compared with the defence the team is about to face. This is the second
   version of this screen to fail on opponent effects, after the combined
   game totals in quirk 55, and the same question should be put to the prop
   screens, where median single-game production is open to it too.

57. **Week 12 was the best week of the season at 7-4 and +2.60 units, and the
   screen I was most confident about went 0 for 2.** Props went 4-1 and are
   now 31-19 at +9.41, a sixth straight winning week. The one total carded,
   North Carolina at Virginia Over 42.25, won at 65. Spreads went 2-3 and are
   22-32-3 at -13.20, still the hole.

   The opponent-quality adjustment from quirk 56 has to be scored against what
   it did. It rejected two Unders and both won:

   | rejected | line | actual |
   | --- | --- | --- |
   | Houston at West Virginia | 71.25 | 65 |
   | Maryland at USC | 57.0 | 56 |

   The Houston one is the sharper lesson because the adjustment was not
   obviously wrong: it moved the projection from 64.1 to 71.0 against a line
   of 71.25, which is a coin flip, and a coin flip landing heads is not
   evidence the coin was read wrong. Maryland at USC won by a single point.
   Neither result refutes the reasoning. What they do is remove the confidence
   the write-up carried.

   Scored across all sixteen Unders that cleared the de-meaned agreement rule:

   - rejected on recent form: 4-5
   - rejected on opponent quality: 0-2
   - cleared and not carded: 3-2
   - all sixteen together: 9-7, which is +1.30 units taken blind

   So the filtering added nothing this week and the category's base rule made
   money without it. That is one week and n=16, against a season where totals
   are 14-18-2 at -5.80, so it is not a reason to drop the filters. It is a
   reason to stop describing them as established. Both were invented this
   month and neither has a scored sample behind it.

58. **Wayshawn Parker took one carry for one yard, the sixth instance of the
   role-versus-workload failure.** He was 1st string at running back on
   Saturday morning's ourlads chart, carried 12.4 times a game on the season
   with a 90.5 offence grade, and Utah won 38-17, which is the game script
   that should have produced carries. He got one. Quirks 28 and 31 said the
   depth chart confirms a role and not a workload; this is the clearest
   instance yet, because every other signal was right and the volume simply
   did not arrive. The other four props all won, so the screens are not the
   problem. There is no pre-kickoff source in this project that would have
   caught it.

59. **The week 12 total was selected but never published, so it is out of the
   record.** North Carolina at Virginia Over 42.25 was built, QA'd and carded,
   and it won at 65, but it did not go to the site, so counting it would
   overstate the record by a win and a unit. It is removed. Week 12 reads 6-4
   and +1.60 rather than 7-4 and +2.60, totals go back to 13-18-2 at -6.80,
   and the season is 67-69-5 with two voids at -9.59.

   The analysis it produced is worth keeping even though the bet is not. The
   opponent-quality adjustment moved that projection from 49.4 to 61.0 and the
   game landed on 65, so on the one occasion the adjustment argued *for* a
   pick it was closer than the unadjusted number. Against that, the same
   adjustment rejected two Unders that both won. One for, two against, and all
   three inside a single week.

   The wider point is a bookkeeping one. `picks_log.csv` is a betting record
   and a pick that was never placed does not belong in it, however sound the
   reasoning was. Worth asking at the end of each week which picks actually
   went out, rather than assuming the card and the published set are the same
   thing.

60. **Week 13 card: five spreads, three totals, five props, and a total
   dropped on the forecast.** UConn at Wyoming Over 45 cleared all four totals
   measures by the widest margin on the board, 50.7 on the model rising to
   58.0 adjusted against a line of 45. Laramie is 37 degrees with a 30 mph
   wind and snow showers at kickoff. It came off and NC State at North
   Carolina Under 53.5 went on in its place, which was 5th of the six that
   cleared and is forecast at 58 degrees with an 8 mph wind.

   This is the first time weather has removed a pick rather than annotated
   one. The thresholds in `check_card_conditions.py` are 20 mph and 50 per
   cent, and 30 mph with snow is far past both. Two other warnings were
   disclosed rather than acted on: Boulder at 21 mph and 51 per cent for the
   UCF spread, where wind costs a scoring edge more than a number, and
   Syracuse at 63 per cent rain for the Hatcher prop.

   UCLA +6.5 is the largest market disagreement this project has produced. The
   model has UCLA by 7.9 and the book has them getting 6.5 at home, a gap of
   14.4 against a board where the next widest is 7.7. UCLA are 10-1, 9-2
   against the spread, allow 14.5 points a game and grade 7th on defence and
   5th in coverage. USC are 8-3 and 3-8 against the spread. A web search
   returned only 2025 results for the fixture and could not confirm the
   number, so it rests on the Odds API feed alone. The known candidate for the
   market's view is Nico Iamaleava, who has not played in four games, with Ty
   Dieffenbach starting since at a 63.7 grade. Taken, with that disclosed.

   The QA caught two false claims before the build: Bowling Green described as
   the lowest-scoring team on the card when Utah State score 17.2 against
   their 17.5, and 41.5 called the second lowest total on the board when at
   least five sit below it. Both were superlatives the registry flagged and
   checking them showed they were wrong, which is the case for keeping that
   check even though most of what it flags turns out to be true.

61. **Never compare a team to the other teams on the card.** The card is an
   arbitrary set of five or thirteen games chosen by the model that week. That
   a defence is the best one on it, or that a total is the tightest of three,
   says nothing about whether the pick wins. Comparisons belong against FBS as
   a whole, which is what every rank column already gives, or against a
   conference where that is the relevant field.

   Four of these were in the week 13 card before it shipped: "the tightest of
   the three totals", "the widest of the three totals", "the tightest cluster
   of the three totals" and "no other opponent here is close". Earlier weeks
   carried more, including "the heaviest workload of any back who cleared the
   screens", "the highest on this card" and "the lowest figure among the ten
   teams in these five games". Some were true and all were noise.

   The superlative registry did not catch them because it keys on a word list
   and these used tightest, widest and cluster. `qa_card.check_card_scope`
   now flags the scope phrase directly, whatever adjective precedes it, and
   `test_card_scope.py` pins nine phrases that must flag and seven that must
   not, the latter including real FBS and conference comparisons so the check
   does not swallow those too.

   A board-wide statement is different and stays allowed: "the widest gap on
   this board" describes the model's output across all 66 games, which is the
   actual universe the pick was chosen from.

62. **The flourish register, and a false claim that no check would have
   caught.** The four card-scoped comparisons in quirk 61 were one symptom of
   a wider habit: state a fact, then append a clause restating it as a
   lesson. Twenty-four instances were in the week 13 card. A sample:

   > the bet is that / is the problem and it is a large one / so the floor is
   > real / rests on the better defence showing up rather than / which is
   > where the number comes from / better than their record suggests / so the
   > market has watched this happen all year / which trims a scoring edge
   > more than it trims a spread / so weather will not do the work / which is
   > the second strike against him / his record is volatile / which no rating
   > accounts for / more often than a touchdown spread implies

   None of it carries information the numbers in the same sentence do not.
   `qa_card.check_flourish` now matches twenty-three patterns of this shape
   and all thirteen picks were rewritten against it.

   Rewriting produced a worse error than the thing it fixed. Reaching for a
   closing line on Clemson I wrote that South Carolina "have not beaten a
   top-40 defence by a touchdown this season". Checking it: they beat
   Oklahoma 42-25 on 31 October and Oklahoma's defence grades 39th. The
   sentence was invented to fill the slot the flourish had occupied.

   Nothing in the QA would have caught it. The superlative registry keys on
   superlative words, the tie checker on rank numbers, the new flourish check
   on phrasing. A plain negative claim about a team's season passes all
   three. The replacement is drawn from the schedule and is checkable: South
   Carolina scored 6 points in each of their last two games. The rule for
   next week is that every sentence about a team's history gets looked up
   before it is written, not after.

63. **Two pieces of jargon in an elliptical sentence.** Every spread opened
   the same way and none of them parsed:

   > UCLA are 10-1 and getting 6.5 at home. The model has them winning by
   > 7.9, the points check by 6.7.

   "Getting 6.5" has no object. "Lay three at home", used on the other four,
   is the same problem from the other side. And "the points check by 6.7"
   drops its verb, so the second half of the sentence only works if the
   reader already knows what a points check is.

   Neither term was defined anywhere in the document. "Model number" and
   "points check" head columns in every facts table and appear throughout
   the prose, and a reader had no way to learn that the first is SP+ with
   home field and the second is each team's own scoring with no rating in it
   at all. The source note now says so, and adds that a pick is only taken
   when the two agree, which is the whole selection rule stated once.

   All five openers now name the favourite, the number and the direction in
   plain words. This is the third pass over the same prose in one session,
   after the card-scoped comparisons and the flourish clauses, and each pass
   found something the previous one left. Writing it plainly the first time
   is cheaper than three rounds of stripping.

64. **"Both estimates" had no antecedent anywhere in the document.** The
   facts table labels its rows Model number and Points check. The prose said
   "both estimates" on all five spreads and "all four measures" on all three
   totals. Nothing in the document connected the two vocabularies, so the
   phrase only resolved for a reader who already knew what the rows were
   called.

   Quirk 63 defined both terms in the source note and still left this,
   because defining a term at the front does not help if the prose then uses
   a different word for it. The fix is to use the table's own labels in the
   sentence: "The model number has UCLA winning by 7.9. The points check has
   them winning by 6.7." For totals, where naming four rows is unwieldy, the
   prose now points at the table directly: "The four numbers in the table all
   land under 53.5."

   `qa_card.check_dangling` flags bare plural referents of this shape, and
   passes real plurals like "both teams are 5-6" and "all four of his misses".

   This is the fourth pass over the same opening sentences. The first wrote
   them, the second stripped card-scoped comparisons, the third removed the
   jargon and elliptical verb, and this one supplied the antecedent that was
   missing from all three earlier versions. Each pass fixed what it was
   looking for and left what it was not.

65. **The points check is out of the card.** It headed a row on every spread
   and total, appeared in every opening paragraph and was defined in the
   source note, and the reader found it confusing rather than useful. Four
   passes went into explaining it better. The right answer was to take it
   out.

   It is a selection input, not something a reader acts on, and the card is
   for the reader. The quantity still does its job: a pick is only taken when
   the model number and each team's own scoring point the same way, and the
   source note says that in those words without naming a term. Nothing about
   how picks are chosen has changed.

   What went: the row from all thirteen picks, the mention from all eight
   spread and total openers, the definition from the source note, and the
   phrase from the no-totals note. Zero occurrences in the rendered document,
   checked against the PDF text rather than the source. The two derived
   totals rows were renamed with it, so "Same check on each side's last four
   games" is now "Last four games each side".

   `qa_card` no longer requires the row on spreads or totals and still checks
   it when a card chooses to show one, the same treatment the Gap and
   Residual rows got. Check count went from 173 to 165.

   The general lesson, on the fifth pass over these same sentences: when a
   term needs explaining more than once, the question is whether it belongs
   in the document at all, not how to word the explanation.
