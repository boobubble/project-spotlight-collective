# Yaarzo XP earning audit and application integration

## Scope and safety

This review covers the existing Yaarzo Auth UUIDs, `social_ledger`, social actions, Chat V5 actions and Proposal 08 revision 4. No hosted query, write, migration or configuration change was made for this task. Proposal 08 was inspected and executed only by the existing disposable Unix-socket PostgreSQL fixture. Proposals 10 and 11 and their rollback files were not edited or executed.

The supplied `github/replica` repository is general prototyping guidance, not an XP provider. No Replica code, service, identity or dependency was introduced. Yaarzo's existing server and database contracts remain authoritative.

## Recovered rule evidence

- The original Yaarzo 2.0 brief calls posts, meaningful comments, reactions, community joins and daily login **potential activities**, but supplies no XP amounts or eligibility thresholds for them.
- The competition brief supplies an **example, administrator-configurable** structure: joining 100 XP, eligible entry 250 XP, first 5,000 XP, second 3,000 XP, third 2,000 XP and ten likes on an eligible entry 300 XP.
- Proposal 08 explicitly merges joining into the eligible-entry reward. There is no standalone competition join action or separate 100 XP ledger event.
- Proposal 08 stores all automatic amounts in `social_competition_settings`; ordinary social actions accept no client XP field. Competitions without a settings row award zero XP.
- Existing `adjust-xp` is an administrator correction/adjustment, not an activity reward rule.
- Level thresholds remain unchanged: level L starts at `250 × L × (L−1)` XP.

## Complete activity-to-XP mapping

| Existing activity | Approved/default XP | Eligibility and recipient | Duplicate/failure protection | Current integration |
|---|---:|---|---|---|
| Join a competition | 0 separately | Joining is not a standalone stored action; the original 100 XP example is merged into eligible entry XP | No separate event exists | Correctly no separate award |
| Submit an eligible competition entry | 250 by default; server-configured 0–10,000 | Published competition, open entry window, entry rules and cap satisfied; matching author and canonical owner; recipient is that verified UUID | `competition_entry:<competition>:<user>`; social request idempotency; transaction rollback | Existing submit action + Proposal 08 trigger; no app-issued amount |
| Win first place | 5,000 by default; server-configured 0–100,000 | One NULL-to-user winner transition after closing; eligible published entry | `competition_win:<competition>:1`; finalization is atomic and one-time | Existing automatic results; manual application path added |
| Win second place | 3,000 by default; server-configured | Configured winner count includes place 2; distinct eligible participant | `competition_win:<competition>:2` | Same finalization path |
| Win third place | 2,000 by default; server-configured | Configured winner count includes place 3; distinct eligible participant | `competition_win:<competition>:3` | Same finalization path |
| Receive ten likes on an eligible competition entry | 300 by default; server-configured 0–10,000 | Ten likes from other accounts on a published, canonically owned competition entry; own like excluded; recipient is entry owner | `competition_likes10:<user>`; once per user ever | Existing like action + Proposal 08 trigger; progress DTO now retains the stored amount |
| Participate in three competitions | No numeric rule | Proposal 08 records the Rising Creator badge; it defines no XP amount for this milestone | Badge uniqueness | No XP invented |
| Create a Feed post | No approved amount | Existing authenticated published post | Existing request idempotency | No XP awarded |
| Create a poem outside a competition | No approved amount | Existing authenticated published poem | Existing request idempotency | No XP awarded; competition poetry entries follow competition rules only |
| Comment or reply | No approved amount and no approved “meaningful” quality measure | Existing published content and valid parent | Existing request idempotency | No XP awarded |
| Like/unlike an ordinary post or poem | No approved amount | Existing interaction toggle | Existing interaction uniqueness | No XP awarded |
| Vote in a competition | No approved amount | Existing eligibility and one-vote rules | Existing vote constraints | No XP awarded to voter |
| Join or leave a community | No approved amount | Existing membership rules | Existing interaction uniqueness | No XP awarded |
| Create a community or community post | No approved amount | Existing ownership/membership rules | Existing request idempotency | No XP awarded |
| Friend request, accept, reject, cancel or remove | No approved amount | Existing relationship rules | Existing friendship constraints and request idempotency | No XP awarded |
| Bookmark, report, share, edit, delete, mark read or change preferences | No approved amount | Existing authorization | Existing action validation | No XP awarded |
| Daily login / Daily Check-in | No approved amount or persisted claim event | Current check-in is not a reward contract | No claim event exists | No XP awarded |
| Chatroom or DM text message | No approved amount | Existing V5 access and persistence | V5 client message idempotency | No XP awarded |
| Chat attachment, reaction, reply, edit, delete, typing or presence | No approved amount | Existing V5 authorization | Existing V5 constraints | No XP awarded |
| Administrator XP adjustment | Administrator-entered integer, not a fixed activity reward | Caller-scoped platform admin and real target profile; negative resulting balance refused | Actor-scoped request ID and ledger uniqueness | Existing audited adjustment retained |
| Snake & Ladder | No authorized ordinary-player settlement contract | Separate deployment; outside this app | No client or duplicate ledger permitted | Not integrated or invented |

## Application work completed

1. Added a server-validated administrator path to the existing Proposal 08 `social_competition_configure` function. The caller must pass Supabase Auth and caller-scoped platform-admin verification. The browser never writes the ledger and no service-role client is used.
2. Added a server-validated administrator path to `social_competition_finalize`. Winner choices are real published entries loaded through the existing admin detail page. Exact entry UUIDs are sent as first/second/third; duplicates, skipped places and malformed responses are not acknowledged.
3. Added Admin Panel → Competitions → Competition XP rewards controls. They remain locked while Proposal 08 is unavailable. New drafts use the documented Proposal 08 defaults and are explicitly labeled unconfigured; existing forms use stored values.
4. Restored `likesMissionXp` in the validated competition-progress DTO. Previously Zod stripped that stored field, making correct editing impossible.
5. Successful configuration/finalization invalidates the existing identity/revision-scoped `social` queries, including XP totals, competition progress, leaderboards and member XP. Failed writes retain form input and do not announce success.
6. No additional SQL migration was authored. The required database and rollback artifacts already exist as Proposal 08 revision 4 and its preserve/release/rollback files. A new Feed/Poetry/chat/community migration without approved numeric rules would invent product behavior.

## Proposal 08 review result

The local fixture completed successfully after applying proposals 01–05 and Proposal 08 to a disposable database. Its checks cover configured and unconfigured competitions, automatic and manual results, entry/place/mission amounts, exact account UUIDs, participant caps, owner integrity, direct-write denial, failed transactions, replayed requests, duplicate submissions, duplicate rewards, real parallel sessions, preserve/rollback and catalog restoration. The run ended with `All local proposal regressions passed. Hosted infrastructure was not contacted.`

This is local compatibility evidence, not proof that hosted Proposal 08 is applied or authorized. Existing known limitations in `08-competition-gamification.changes.md` remain, including the privileged hard-delete cascade risk and the need for a staging-copy review.

## Files changed

- `src/lib/social/competition-rewards.ts` — strict admin configuration/finalization DTOs and documented defaults.
- `src/lib/social/competition-rewards.server.ts` — caller-scoped admin checks, Proposal 08 RPC calls and response validation.
- `src/lib/social/competition-rewards.functions.ts` — authenticated, private/no-store server functions.
- `src/components/social/competition-rewards-admin.tsx` — existing-admin-screen reward configuration.
- `src/components/social/finalize-competition-dialog.tsx` — real-entry manual finalization with pagination.
- `src/components/social/workspace.tsx` — mounts the controls only in admin Competitions.
- `src/lib/social/contracts.ts` — preserves stored ten-like mission XP.
- `src/test/competition-rewards-server.test.ts` — authorization, UUID, validation, malformed/failed response and DTO tests.
- `src/test/competition-rewards-admin.test.tsx` — unavailable, success, failed-save and duplicate/winner workflow tests.
- `src/test/competition-hub.test.tsx`, `src/test/social-workflows.test.tsx`, `src/test/competitions.test.tsx`, `src/test/admin-workflows.test.tsx` — affected fixture/module updates.
- `roadmap.md` and this report — current evidence and remaining approvals.

## Verification results

- Full application suite: **325 tests passed across 59 files** (`bunx vitest run --maxWorkers=2`). This includes 14 new application tests.
- Proposal 08 disposable database: full `db/validation/run-local.sh` passed, including rule, parallel-session, preserve/rollback and catalog-restoration checks. Hosted infrastructure was not contacted.
- Platform compilation after the final source changes: **build OK**.
- New-file lint: **0 errors and 0 warnings**. `git diff --check` passed. Existing untouched lines in older social files retain their prior formatting diagnostics; no lint rule or configuration was weakened.
- Chromium at 1280×1800 and settled 390×844: signed-out `/admin/competitions` requires an administrator, exposes no Reward settings button, has no final horizontal overflow and produced no page errors. Screenshots were inspected after the responsive padding transition completed.
- Registered administrator configuration, member earning, real hosted failure/duplicate handling and account switching remain unverified because no authorized hosted test sessions were available.

## Remaining work and verification limits

- Applying Proposal 08 requires the owner's separate approval and a staging-copy check. Until then the new controls stay unavailable and no activity XP is claimed.
- Real hosted success/failure/duplicate/account-switch checks require authorized administrator and member sessions. No account, role, reward or ledger row was created for testing.
- Feed, Poetry, chat, daily login and community XP need explicit approved amounts and eligibility rules before any SQL or award integration can be prepared honestly.
