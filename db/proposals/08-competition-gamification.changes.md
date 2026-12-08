# Proposal 08 — revision 2 review notes

Review only. Nothing here has been run on the hosted project (`eryvhdthinvdhsbmvwyj`).

## Audit of the existing workflow (read-only)

- `social_execute('submit')` creates a text `post` row under the competition plus an owner row. It already locks the competition row and refuses a second entry by the same person.
- `social_execute('calculate-results')` is admin-only, runs after closing time, picks the entry with the most votes (ties: earliest, then id), sets `winner_id`, closes the competition and notifies the winner. It awards no XP. Its only caller in the app is the admin item "Calculate results" in `src/components/social/workspace.tsx`.
- `social_execute('edit')` already refuses date changes once a competition has entries.
- `category` on `social_entries` is free text typed by the author (the hosted data holds values such as an empty string and `dddddd`), so it cannot decide a badge.
- The hosted project currently has no competitions, so there is no data to migrate.

## Findings and resolutions

| # | Finding | Resolution |
|---|---------|------------|
| 1 | Participant cap could be raced | `social_competition_submission_guard` runs before every competition entry insert, whoever writes it. It takes `FOR UPDATE` on the competition row, then checks finalization, duplicate participation and the cap in that transaction. Every row ever submitted counts towards the cap. |
| 2 | Manual finalization conflicted with `calculate-results` | One model: a competition is finalized exactly once, when `winner_id` goes from NULL to a user, and that value is immutable afterwards. Each competition has one `result_mode`. `votes` (default, and every competition without settings): the existing action decides, unchanged; a trigger records place 1 for its choice and, for a configured competition, places 2..`winner_count` by the same ordering. `manual`: only `social_competition_finalize` works; the existing action is refused with `manual_results_required`. |
| 3 | `entry_type` was not enforced | Only `text` and `poetry` exist (table constraint and `unsupported_entry_type` from the configure function). Both use the existing text submission. The guard rejects any entry with an image path or a kind other than `post`, and for `poetry` requires at least two non-empty lines, on insert and on edit. No image or audio entry is advertised. |
| 4 | Settings could change after participation began | `social_competition_settings_guard` on the settings table, for every writer including `service_role`. See the table below. |
| 5 | Badge matching relied on a regex over category | Category is no longer read. `poetry-master` counts published entries in competitions whose configured entry type is `poetry`. `storyteller` was removed: no stored fact can verify it. `community-favourite` is computed from real likes by other people, not from a ledger row. |

## What may change, by state

| State | Editable |
|-------|----------|
| Draft, or published with no entries | Everything |
| Published with at least one entry | `featured`; `maxParticipants` may be raised or removed, never lowered or newly introduced |
| Closed, no results yet | `featured` |
| Finalized | Nothing |

Start date, end date and community live on the competition row: the existing edit action already refuses them once an entry exists, and a new trigger refuses them for privileged direct writes too. Publishing, closing and the feature switches keep their existing rules.

## Behaviour changes to existing functionality (explicit, none silent)

1. A competition **without** a settings row behaves as before, with one addition: when its automatic result is calculated, one row is written to `social_competition_results` (place 1, 0 XP) so wins and the champion badge are real. No XP is issued.
2. A competition **with** settings in `votes` mode: the existing action still picks the same winner; places 2 and 3 and the configured XP are added.
3. A competition configured as `manual`: the existing "Calculate results" action is refused. This is opt-in per competition and can only be chosen before the first entry.
4. `winner_id` can no longer be changed or cleared once set, and can only be set to someone with a published entry in that competition. The existing action already satisfied both.
5. A competition entry can no longer carry an image path. The existing submit action never set one.

## XP ledger

- Amounts are read from the settings row inside the database; the client payload has no XP key (`social_execute` rejects unknown keys; `configure` is admin-only and bounded by table constraints: entry ≤ 10,000, places ≤ 100,000, first ≥ second ≥ third).
- Keys: `competition_entry:<competition>:<user>`, `competition_win:<competition>:<place>`, `competition_likes10:<user>`. The hosted ledger already has a unique index on `event_key`.
- Entry and mission XP use `ON CONFLICT DO NOTHING`. Winner XP does not: a conflict means the reward was already issued, so the whole finalization is rolled back (results, winner, notifications).
- Every reason names the competition id. Existing ledger rows and balances are not touched. There is no wallet or coin feature.

## Rollback

- Removes exactly the 3 tables, 10 functions and 5 triggers this proposal adds. No pre-existing function, grant or policy was replaced, so there is nothing to restore; the fixture proves the catalog is identical to its pre-08 snapshot afterwards.
- Kept: all XP in `social_ledger`, `winner_id` and status on competitions, notifications, audit rows.
- Lost unless preserved: settings, places 1–3 history, earned badges.
- Procedure: run `rollback/08-competition-gamification.preserve.sql` (copies the three tables into the private schema `social_archive`), then the rollback file. The rollback refuses to run while that history exists without a complete, current archive. Discarding on purpose needs `SET yaarzo.p08_discard_history='yes';` in the session.
- The archive schema is deliberately left in place after rollback. Restoring it after a re-apply is a manual, reviewed step (described in the schema comment).

## Known limitations

- No admin screen yet for settings or picking winners; the two functions exist only in this proposal.
- Entries stay text only; no thumbnails.
- A withdrawn entry keeps its slot under the cap and its entry XP; its author cannot re-enter.
- An entry can still be edited by its author until the competition is closed (existing behaviour, unchanged).
- A banned winner is not excluded automatically; the existing vote ordering has no such rule either.
- Ties are broken by submission time then id, as in the existing action.
- The poetry rule (two non-empty lines) is a minimal structural check, not a quality check.
- Verified only on the disposable local fixture with stand-in roles. Hosted RLS, role membership and trigger order must be re-verified on a staging copy.
