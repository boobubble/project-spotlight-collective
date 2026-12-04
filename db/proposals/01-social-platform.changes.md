# Proposal 01 — corrections (review only, not applied)

Nothing here has been run against DEV or production. Only the disposable local Unix-socket fixture (`db/validation/run-local.sh`) executed these files.

## Change summary
1. **Rollback order** (`rollback/01-social-platform.rollback.sql`)
   - Order is now: revoke → policies → triggers → functions → indexes → tables. Previously functions were dropped before the RLS policies that call them, which fails without CASCADE.
   - No CASCADE anywhere; an unexpected dependency aborts the transaction.
   - Explicit `REVOKE ALL ... FROM PUBLIC, anon, authenticated, service_role` on every proposal function and table.
   - Adds the new `social_community_members` function; `SET LOCAL lock_timeout='10s'`.
   - Profiles, user_roles, app_role, Auth, Realtime, Storage and chat objects are untouched (checked by the fixture after rollback).
2. **Community roster**
   - `social_page` runs as the caller, so the restricted profiles policy hid members who share no chat room or DM.
   - New `social_community_members(community, page)` (SECURITY DEFINER) returns only `userId`, `name`, `role`. It works only for a signed-in, non-banned member of a readable community. Username, bio, avatar and gender are never returned. Profiles RLS is unchanged.
   - Owner comes from `social_entry_owners`, not `author_id`. Ordered owner → moderators → members, then name and id.
3. **Deterministic ordering**
   - `jsonb_agg(... ORDER BY ...)` is now used for feed/section entries (rank, created_at DESC, id), profiles (rank, display_name, id), notifications and ledger (created_at DESC, id), and the roster. Comments, detail children and topics already had this.
   - Paging keeps 30 items per page plus one look-ahead row.
4. **Least-privilege grants**
   - Every new table: `REVOKE ALL FROM PUBLIC, anon, authenticated`, then `GRANT SELECT TO authenticated` (read through RLS) and `GRANT ALL TO service_role`. This removes the Supabase default write/anon grants.
   - Every function: `REVOKE ALL FROM PUBLIC, anon, authenticated`. Only RPCs and the helpers that policies call get `GRANT EXECUTE TO authenticated, service_role`. Trigger functions and `social_entry_self_visible` are not callable by clients.
   - The DEV model is unchanged: clients only read through RLS, and all writes go through `social_execute`.
5. **XP ledger (coins stay out of scope)**
   - Ledger `CHECK(currency='xp')`. The leftover `adjust-wallet` / `coins` branches are removed, and `balance` is dropped from the page DTO (the app contract already omits it).
   - Negative-total protection: `insufficient_xp`, serialized by a per-target advisory lock.
   - Duplicates: per-actor request idempotency (payload hash) and `UNIQUE(actor_id,user_id,currency,request_id)`.
   - Adjustments are admin-only. Leaderboard XP comes from `social_visible_xp` and is limited to profiles the caller may see; ledger rows stay private.
6. **Validation fixes**
   - Stale coin tests (wallet credit, competition reward) are replaced with XP and settlement checks.
   - The fixture now also runs the 05→03 and 01 rollbacks.

## Known issue outside this scope
`rollback/02-chat-attachment-policies.rollback.sql` names `yaarzo_can_upload_chat_attachment()` with the wrong signature. It was left unchanged (this request covers proposal 01 only) and is skipped in the fixture.

## Installation checklist (requires separate approval)
1. Export the schema and take a provider backup. Confirm `chat_private.is_restricted`, `current_user_has_role`, `chat_is_staff`, `chat_can_read_room` and `chat_is_conversation_member` exist.
2. Run `nix shell nixpkgs#postgresql_16 -c bash db/validation/run-local.sh`. All checks must pass.
3. Apply `01-social-platform.sql` as one transaction with `ON_ERROR_STOP=1`.
4. Verify that `anon` has no privilege on `social_*` tables or functions, and that `authenticated` has SELECT only.
5. Regenerate types, then sign in with real admin, member and non-member accounts and run the plan below.
6. Rollback (if needed): export the social data, roll back 05→02 first, then run the 01 rollback.

## Regression test plan
Items marked "fixture" are covered locally. Everything still needs hosted checks with real sessions.
- Feed: create, edit, delete (moved to draft), confession anonymity, stable order across pages 0/1 — fixture plus hosted.
- Friends: request uniqueness, accept/reject/cancel/remove, notifications — fixture.
- Communities: create, join, leave, owner transfer, moderator rules; roster for a member with no shared chat room; minimal roster fields — fixture.
- Likes/comments: toggle, replies, delete-comment, owner notification — fixture.
- Notifications: owner-only read, mark-read, ordering — fixture.
- Competitions: single submission and vote per user, no self-vote, admin settlement once, no currency reward — fixture.
- XP: admin-only, idempotent replay, no negative total, coin action rejected, private ledger, visible aggregate — fixture.
- Moderation/admin: bans block reads and writes, feature flags, maintenance, admin-only configuration — fixture.
- Privileges: anon denied, authenticated read-only, trigger functions not callable — fixture.
- Rollback: no CASCADE, nothing `social_*` left, profiles/chat preserved — fixture.
