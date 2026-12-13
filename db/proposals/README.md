# Review-only infrastructure proposals

None of these files has been applied to the hosted project. Application functions return unavailable states when the contracts are absent. Never execute them against hosted infrastructure during startup, rendering, verification or automatically. The disposable local validation fixture is explicitly separate.

## Approval order
1. Review `01-social-platform.sql` with an account authorized to approve additive infrastructure. It creates only new `social_*` tables/functions/policies. Existing table definitions, profile RLS, grants, Auth settings and Chat V5 RPCs are not replaced.
2. Create the missing **private** `chat-attachments` bucket through the native Storage API: 5 MB per image; PNG, JPEG, WebP, GIF only. Bucket creation cannot be performed with SQL. Then review `02-chat-attachment-policies.sql`. Inspect all existing permissive storage policies first; a broad old policy can widen access.
3. After separate approval and execution, regenerate managed types, validate contracts, sign in with real authorized users, verify create/read/update/delete and cross-user isolation, and remove only newly created verification data with approval.
4. Review `03-room-management.sql` after proposal 01: owner/admin metadata edits, existing-member ownership transfer, member removal, protected lobby/staff rules, serialized writes, idempotency and a separate audit table. It would modify existing chat rows only on explicitly authorized calls; no current row has been changed.
5. Review `04-admin-catalog.sql`: version-checked administrative content/configuration catalogs, caller-authorized reads, request replay and audit history. Catalog records are not provider execution, automatic SEO publication, bot operation, payment charging or reward issuance.
6. Review `05-global-roles.sql`: audited grant/revoke operations on the existing separate role table, serialized authorization checks and protection against self-revocation/last-admin removal. No current role has been assigned or revoked.

## Contracts
`social_page(section, search, page, filter, entry_id, period, admin)` returns the validated page DTO in `src/lib/social/contracts.ts`; 30-item pages use stable ID tie-breakers and one-row lookahead. All reads execute as the authenticated caller, preserving existing profile visibility. Private contribution ownership is separated from anonymous public content. Anonymous author IDs/names never enter confession DTOs.

`social_execute(action, payload)` derives identity from `auth.uid()` and uses an actor-scoped request UUID and payload hash. It implements content CRUD, comments/replies, likes/bookmarks, moderation/reporting, friendship state transitions, community membership, competition submission/voting/results, preferences/announcements and XP-only ledger operations (no coins or wallet). Direct table writes are not granted to authenticated clients. Every new public table has explicit grants before RLS. Existing global bans apply. The proposed rate default is 60 mutations per actor per minute; review this new default before approval.

Votes are unique per user **per competition**; self-voting is denied. Submissions are unique per user per competition. Results can be computed only by administrators after the closing time, with ties resolved by earliest submission then UUID. Finalized competitions cannot be edited or recalculated. XP adjustments require admin authority, a nonzero integer amount within ±1,000,000, a reason, a user, and a request UUID. No client balance/XP writes exist.

Media on social posts/profiles is intentionally not enabled by this proposal: secure media association and private retrieval need additional reviewed contracts. The existing Chat V5 image path is the only prepared upload path. Live audio/video needs a real compatible provider/engine and credentials or a supplied existing implementation. Monetization, subscriptions, payments, backup, SEO automation, bots and transactional message-notification delivery do not become implemented services merely because a configuration screen exists.

Community detail includes privacy-scoped member rosters and paginated posts; role assignment, removal and ownership transfer are owner/moderator/admin checked. Submission visibility inherits its parent competition and community. Anonymous content returns only caller-relative ownership, never its author's identity; confession actions are excluded from the ordinary admin audit to avoid author correlations. Database owners still have privileged access to private ownership/request rows.

## Repeatable isolated validation
Run `nix shell nixpkgs#postgresql_16 -c bash db/validation/run-local.sh` from the project root. It creates a disposable cluster under `/tmp`, uses only its Unix socket with TCP disabled, applies fixture dependency stand-ins plus the five proposals, runs transaction-rolled-back security/workflow regressions, and stops the cluster. It never reads hosted credentials or connects to the protected project. The fixture is not a full copy of hosted schema, RLS or provider behavior; passing it does not authorize hosted application.

## Recovery / rollback
Before approval, export the existing schema and take the provider's supported database backup. Review dependencies and grants. If deployment must be rolled back, first restore the prior application commit through the platform's supported recovery flow, then revoke access to **new** `social_page`/`social_execute` functions only. Keep all new rows intact for recovery; do not drop tables or alter existing profile/chat policies or roles. A database owner should create a separate reviewed rollback migration after preserving new social data. Never remove chat attachment bytes or associations during rollback.

## Verification still required
SQL syntax and contract tests are local checks, not proof that these functions execute on the hosted database. Check timestamps, triggers, invoker RLS, anonymous-ID isolation, aggregate visibility, direct mutation denial, moderation rank, idempotency replay, parallel vote attempts, competition settlement, negative XP attempts, notification ownership and each enabled feature using real sessions before marking any service complete.

## Proposal 08 — competition gamification (unapplied, revision 4)

Files: `08-competition-gamification.sql`, `rollback/08-competition-gamification.preserve.sql`, `rollback/08-competition-gamification.rollback.sql`, `rollback/08-competition-gamification.release.sql`, review notes in `08-competition-gamification.changes.md`.

Status: **review only**. Never executed against the hosted project. Passes the disposable local fixture (rule tests, real parallel-session tests, rollback and restoration tests). The fixture is not the hosted database: hosted roles, RLS and the real `social_execute` body must be re-checked in a staging copy before approval is acted on.

Apply order: after proposal 01. Rollback order: preserve file first (sets the maintenance lock and archives history), then rollback file. To abandon a preserve, or before preserving again over an older archive, run the release file; it renames archives and never drops them.

## Proposal 09 — chat sprint (request6410, unapplied)

`09-chat-postgres-changes.sql` is an approval-only additive publication proposal; it has not been executed or locally SQL-validated. `09-chat-sprint-review.md` records the current read-only hosted evidence and conflicts: the private 5MiB image bucket already exists, V5 still rejects non-images, and room TTL infrastructure is absent. Existing message/reaction hints and polling stay active until authenticated CDC delivery is verified. Broader attachments and expiry need separately approved secure interfaces; no V5 RPC or storage policy is replaced.
