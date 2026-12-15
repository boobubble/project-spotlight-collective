# Proposal 08 — revision 4 review notes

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

## Corrections carried over from revision 3 (all still in revision 4)

### Audit of the submission and owner-row path (read-only)

- `social_entry_owners(entry_id PRIMARY KEY, user_id NOT NULL)` is the private, canonical owner record; `social_owns_entry` and every ownership check in `social_execute` read it. `social_entries.author_id` is the public display identity and is NULL for anonymous kinds.
- `social_execute('submit')` locks the competition row, refuses a second entry by looking at **owner rows only**, inserts the entry with `author_id = auth.uid()`, then inserts the owner row. The two always match on this path.
- Nothing in proposal 01 forces them to match for other writers. `service_role` and the owner role can insert an entry without an owner row, with a NULL author, or add an owner row naming someone else. `transfer-community` is the only action that rewrites an owner row, and only for communities.
- Revision 2 gaps that followed: the duplicate check in the entry guard read `author_id` only; the entry reward trigger paid `NEW.user_id` of any owner row attached to a competition entry without checking the author or the status; an entry could be moved into a competition with `UPDATE ... SET parent_id`.

### Resolutions

| # | Finding | Resolution |
|---|---------|------------|
| 1 | Entry reward not validated | `social_competition_on_entry()` now loads the entry and requires: it is a `post` under a competition, `status='published'`, and `author_id = NEW.user_id`. Otherwise it raises (`invalid_submission_owner`, `submission_not_published`), so the owner row is not stored and no XP or badge is issued. It does not depend on the guard below: the fixture switches that guard off and the reward trigger still rejects. The ledger key `competition_entry:<competition>:<user>` with `ON CONFLICT DO NOTHING` keeps it idempotent. Badge counts, the streak and the likes mission only count entries whose owner row matches their author. |
| 2 | Participant identity | For a competition entry: the author must not be NULL and cannot change; the owner row must equal the author and cannot be reassigned; an entry cannot be moved into, out of, or between competitions. Duplicate participation is refused when **either** `social_entry_owners.user_id` or `social_entries.author_id` already names the person, so NULL or mismatched authors (rows that predate the guards) and ownerless direct entries are all counted. New trigger `social_competition_owner_check` (owner rows) and `social_competition_submission_change` (entry updates); both take the competition row lock first, like the entry guard, so the cap guarantee is unchanged. |
| 3 | Preserve and rollback | A stored maintenance lock spans both files, and the rollback compares archive and live tables in both directions. See below. |

### Maintenance lock and rollback

- `social_competition_maintenance` holds one row. While `locked` is true, every insert, update, delete and truncate on the three history tables and every new competition entry is refused with `competition_maintenance`, for every writer including `service_role`. API roles can neither read nor write the row. A missing row counts as locked.
- The check reads the row `FOR SHARE`: it waits for a preserve in progress, and a `REPEATABLE READ` or `SERIALIZABLE` transaction whose snapshot predates the lock fails with a serialization error instead of reading the old value.
- `preserve.sql`, in one transaction: takes `SHARE ROW EXCLUSIVE` on the three tables (waits for open writes, blocks new ones), sets the lock, copies the tables into `social_archive`. It refuses when the lock is already held or an archive exists. It never overwrites or drops an archive.
- `rollback.sql` takes `ACCESS EXCLUSIVE` on the tables, then refuses unless the lock is held and, for each table, the archive exists and equals the live table in both directions (`EXCEPT ALL` each way: live rows missing from the archive, and archived rows no longer live). An empty table still needs its archive.
- `release.sql` abandons a preserve or makes room for a new one: clears the lock and renames each archive table to a dated `_superseded_` name. Nothing is dropped.
- Discarding history needs `SET yaarzo.p08_discard_history='yes';` in the session and reports each table's row count as a warning.
- Activity that changes no competition history (likes, votes, comments, ordinary posts) keeps working during the window. XP is in `social_ledger`, which the rollback keeps.
- Removes exactly the 4 tables, 15 functions and 14 triggers this proposal adds. No pre-existing function, grant or policy was replaced; the fixture proves the catalog is identical to its pre-08 snapshot afterwards, twice (apply, rollback, apply, rollback).
- Kept: all XP in `social_ledger`, `winner_id` and status on competitions, notifications, audit rows.

### New server messages

`invalid_submission_owner`, `submission_not_published`, `submission_owner_locked`, `competition_maintenance`. The app has no per-message handling for competition actions, so no application code changed in this revision.

## Revision 4: owner rows of competition entries cannot be deleted

Targeted change only. `social_competition_owner_guard()` now also handles `DELETE`, and the trigger `social_competition_owner_check` is `BEFORE INSERT OR UPDATE OR DELETE`. Nothing else in the migration changed; `social_execute` is still untouched.

| Write | Result |
|-------|--------|
| `DELETE` of the owner row of a competition entry (published, withdrawn or in a finalized competition) | Refused with `submission_owner_locked` |
| `DELETE` of the owner row of any other entry (ordinary post, poem, community, the competition record itself) | Unchanged: succeeds for a role that holds the privilege |
| `TRUNCATE` of `social_entry_owners` while it holds the owner row of a competition entry | Refused with `submission_owner_locked` (see below) |
| `DELETE` by the API role (`authenticated`, `anon`) | Unchanged: `permission denied`, that role never had `DELETE` on the table |
| Hard `DELETE` of the entry row itself by a privileged role | Unchanged: the existing `ON DELETE CASCADE` still removes the owner row with it |

The rule is a row trigger on the table, so it applies to `service_role`, the SQL editor and any future function, not only to the application RPC. The delete branch takes no lock: it only ever refuses, so it cannot wait on, or deadlock with, a submission or a finalization.

One addition beyond the literal wording, needed for "direct database writes": a row trigger does not fire on `TRUNCATE`, so the same function is also attached as `social_competition_owner_truncate` (statement level). No new function. The rollback file drops this trigger with the others. Side effect to know about: `TRUNCATE public.social_entries CASCADE` by the database owner is now refused while competition entries with owner rows exist, because it cascades to the owner table.

### Withdrawal flow (documented, not changed)

Withdrawal is the existing `social_execute('delete')` action called by the entry's owner. It was read, not edited:

1. It refuses when the entry is settled (`settled_content`).
2. It sets the entry's `status` to `draft`. It deletes no row.
3. The entry row and its owner row both stay. So the person still counts as a participant: the slot under the cap stays taken, they cannot enter that competition again (`submission_unavailable`), and entry XP and badges already earned stay.
4. A draft entry is not eligible to win and stops counting towards new badges.

Because withdrawal never deleted the owner row, the new rule does not touch it. The tests confirm the flow end to end, including with deletes running against it in parallel. Whether a withdrawn person should get their slot back is a product decision and is left as it was.

## Evidence (all local, disposable database on a Unix socket)

Reproduce from the project root:

```
nix shell nixpkgs#postgresql_16 -c bash db/validation/run-local.sh
bunx vitest run --maxWorkers=2
```

| File | What it runs |
|------|--------------|
| `db/validation/run-local.sh` | Creates the throwaway cluster, applies proposals 01-05 and 08, runs everything below |
| `db/validation/competition-regressions.sql` | Rule checks in one transaction, sections A-E plus the "Revision 4" block (148 checks) |
| `db/validation/competition-concurrency.sh` | Real parallel sessions, tests 1-16 (10-16 are revision 4) |
| `db/validation/competition-preserve-rollback.sh` | Preserve, refused writes, tampering by insert/update/delete, rollback; then release, abandon, discard |
| `db/validation/competition-rollback-check.sql`, `snapshot.sql` | Catalog comparison with the pre-08 snapshot and the pre-08 workflow after rollback |

Each new safeguard was also removed in a scratch copy to confirm a test fails without it: owner column in the duplicate check, the reverse comparison in the rollback, the reward trigger's own validation, and `FOR SHARE` in the lock check.

### Revision 4 evidence

Command (from the project root, local packages only):

```
nix shell nixpkgs#postgresql_16 -c bash db/validation/run-local.sh > p08-rev4-validation.log 2>&1; echo "exit=$?"
```

Result: `exit=0`. 148 rule checks (129 before, 19 new), 16 parallel-session checks (9 before, 7 new), preserve/rollback checks unchanged and passing, pre-08 catalog restored exactly after rollback (the new trigger included). The full output is saved as `p08-rev4-validation.log` beside the review copies.

New rule checks, `db/validation/competition-regressions.sql`, block "Revision 4" (each line is one assertion that raises `FAILED:` and stops the run when false):

- direct `DELETE` by entry id, by user id, unqualified, and `TRUNCATE`: all refused with `submission_owner_locked`
- after the refused writes, one fingerprint over the XP ledger, results, badges, owner rows and entries is identical, and the participant count is unchanged
- API role: still `permission denied`
- refused delete opens no second entry for that person
- withdrawal: entry becomes draft; entry row, owner row, slot, XP and badge kept; no re-entry; the slot still counts under the cap; owner row of a withdrawn entry cannot be deleted
- after finalization: owner row of the winning entry cannot be deleted; results, winner XP and badges identical
- ordinary post: owner row delete succeeds and removes exactly one row; can be written back
- owner row of the competition record itself: outside the rule
- privileged hard delete of an entry row still cascades to its owner row

New parallel-session checks, `db/validation/competition-concurrency.sh`, numbers 10 to 16:

- 10 `service_role` direct delete: refused for a competition entry, state identical; allowed for an ordinary post
- 11 delete while a finalization transaction is held open: refused; finalization commits with 2 places, winner XP once, 3 owner rows; a later delete is refused and the fingerprint is identical
- 12 eight deletes against two simultaneous finalizations: all 8 refused, one finalization, winner XP once
- 13 four deletes and four resubmissions by the same participant: all refused, 1 entry, 1 owner row, entry XP once
- 14 eighteen delete attempts against six simultaneous submissions, cap 3: all refused, 3 entries, 3 owner rows, 3 XP rows
- 15 delete while a submission transaction is held open: refused; the submission commits
- 16 normal withdrawal with three simultaneous deletes: withdrawal succeeds, deletes refused

The two new safeguards were each removed in a scratch copy and the run repeated: without the delete check the run stops with `FAILED: owner delete: direct DELETE of a competition entry owner row is refused, unexpectedly succeeded` (exit 3); without the truncate trigger it stops with `FAILED: owner delete: TRUNCATE of the owner table is refused while competition entries exist, unexpectedly succeeded` (exit 3).

## Known limitations

- No admin screen yet for settings or picking winners; the two functions exist only in this proposal.
- Entries stay text only; no thumbnails.
- A withdrawn entry keeps its slot under the cap and its entry XP; its author cannot re-enter.
- An entry can still be edited by its author until the competition is closed (existing behaviour, unchanged).
- A banned winner is not excluded automatically; the existing vote ordering has no such rule either.
- Ties are broken by submission time then id, as in the existing action.
- The poetry rule (two non-empty lines) is a minimal structural check, not a quality check.
- **Unresolved integrity risk:** a privileged role can still hard-delete a competition entry row itself; its owner row goes with it (existing cascade, deliberately unchanged in revision 4, and covered by the test "cascade: privileged hard delete of an entry row still removes its owner row"). Closing it needs a separate decision, because it would change how an administrator removes content. That frees the slot and lets the person enter again; entry XP is still issued only once per person and competition.
- An ownerless entry written directly by a privileged role still occupies a slot and can still be picked by the existing automatic result; it earns entry XP only once its matching owner row exists.
- A preserve can deadlock with a transaction that already wrote one history table and then needs another; PostgreSQL aborts one of them and nothing is half-written. Run the preserve in a quiet window.
- A role that can switch triggers off can bypass the maintenance lock; the rollback's own comparison is what catches that.
- Verified only on the disposable local fixture with stand-in roles. Hosted RLS, role membership and trigger order must be re-verified on a staging copy.
