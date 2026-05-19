# Elo System V1 (MVP)

This document defines the production-ready MVP Elo rules for PlayX League.

## Goals

- Keep team outcome as the primary ranking signal.
- Reflect personal impact so a top performer is not always equal to passive teammates.
- Avoid Elo inflation/deflation from rounding drift.
- Make the algorithm deterministic and auditable.

## Data Source of Truth

- Player Elo: `public.profiles.total_rating`
- Default Elo for new players: `800`
- Match result source: `public.matchmaking_matches` + `public.match_participants`

## Team Elo Core

For each side (`ct`, `t`):

1. Compute side average Elo: `R_side_avg`.
2. Compute expected score:

`E_ct = 1 / (1 + 10 ^ ((R_t_avg - R_ct_avg) / 400))`

`E_t = 1 - E_ct`

3. Use actual result `S` per player (`W=1`, `L=0`, `D=0.5`).
4. Base per-player delta before personal modifier:

`base_delta = K * (S - E_side)`

## Dynamic K-Factor

- `< 16` played matches: `K = 40`
- `16..80` matches: `K = 28`
- `81..300` matches: `K = 20`
- `> 300` matches: `K = 14`

`played matches` comes from `profiles.total_matches_played` before applying current match.

## Personal Modifier

Personal impact is measured from this match participant row:

- `kpr = kills / rounds`
- `apr = assists / rounds`
- `dpr = deaths / rounds`
- `adr_norm = clamp(adr / 100, 0, 1.8)`

Raw performance:

`perf_raw = 0.45*kpr + 0.20*apr - 0.20*dpr + 0.15*adr_norm + mvp_bonus`

`mvp_bonus = 0.05` when `is_mvp = true`, else `0`.

Team-normalized multiplier:

`multiplier = clamp(perf_raw / avg(perf_raw_team), 0.85, 1.15)`

Per-player unrounded delta:

`delta_raw = base_delta * multiplier`

## Anti-Drift Team Normalization

After rounding `delta_raw` to integer per player, team sums are corrected so:

`sum(final_delta_team) = round(sum(base_delta_team))`

Residual-based +1/-1 distribution is used to preserve exact team totals.

## Idempotency

Elo is applied exactly once per matchmaking match.

- `matchmaking_matches.elo_applied_at`
- `matchmaking_matches.elo_version`

If `elo_applied_at` is not null, recalculation is skipped.

## Audit Log

Each Elo update writes to `public.rating_changes`:

- `match_id`, `history_match_id`, `profile_id`
- `old_rating`, `new_rating`, `delta`
- `k_factor`, `expected_score`, `actual_score`
- `performance_multiplier`, `elo_version`

## Integration Point

`public.match_import_result(...)` should:

1. Save participants/result.
2. Recalculate profile stats (`kd_ratio`, `adr`, `winrate`, `total_matches_played`).
3. Call `public.apply_match_elo(p_match_id)`.

Important: stats recalculation must not overwrite `profiles.total_rating`.

## Version

- Elo version tag: `v1_team_expected_personal_weighted`
