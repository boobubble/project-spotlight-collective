# Yaarzo restoration and Chat V5 — completion report

## Chat sprint — 2026-12-13 (request6410)
- Added filtered INSERT/UPDATE CDC wake-ups while keeping existing Broadcast/reaction hints, personal channels, guests, authorization, history reconciliation and adaptive polling. Publication is currently empty; proposal 09 is review-only and unapplied, not a hosted latency improvement claim.
- Cursor-aware emoji insertion and selection replacement respect 2,000 characters. Search uses verified user/guest V5 pages, 320ms debounce, auth/target/query fencing, literal matching, deleted-body exclusion, bounded 500-row scans and older-history continuation.
- Type-aware private attachment rendering derives MIME kind; image upload allowlist and 5MiB V5 limit remain unchanged. The private bucket exists. Room TTL is absent and unavailable; no insecure direct search, hard-delete expiry or Storage policy was added.
- 185 tests pass; real guest send/reload/search/missing-query/delete/search-exclusion/sign-out verified at 949×551 and mobile 390×844, with no runtime errors or horizontal overflow. No authenticated hosted CDC or real non-image upload claimed. See yaarzo-chat-sprint-report.md.

## Current Feed reference + security review — 2026-12-06 (task6287)
- Three-column Feed, 70px top navigation, compact 112px welcome, composer/filter bands, right-side caller-scoped social widgets and mobile expandable highlights implemented. Existing mutation and authorization handlers preserved. Games/wallet still excluded; no reference balances or fake activity introduced.
- 127 tests pass; changed-source lint zero errors/warnings; automatic build OK. Full lint remains 1,705 generated integration formatting errors plus eight warnings.
- Reference-size 1365×768, tablet 1036×551 and mobile 390×844 screenshots inspected. Composer account prompt, Create Post, account dropdown and notifications navigation verified; no overflow/runtime errors. Signed-in visual/action testing unavailable.
- Latest read-only storage inspection supersedes earlier missing-bucket notes: private chat-attachments bucket now exists with 5MiB image limit; SELECT policy joins attachment/message rows with RLS enabled and caller-scoped room/DM checks; INSERT policy explicitly binds u/<auth.uid>/ paths. No changes applied. Two scanner findings retained (not marked fixed or ignored); live unrelated-user access tests remain unverified.
- Known-leaked-password protection still disabled according to current scan; owner must enable it in Supabase Dashboard. Deep/code and dependency scans are stale, so this is not a clean-security claim. See yaarzo-feed-reference-report.md.

## Current presentation continuation — 2026-12-06 (task5952)
- Shared dark-only neon tokens now apply to social pages, chat, administration, account forms and portaled dialogs. New section headings, feed composer entry, post/friend cards, profile identity treatment, quick navigation and account settings shortcut preserve existing service calls.
- 127 regression tests pass; changed-source lint has no errors and one existing fast-refresh warning. Automatic build OK. Full lint still fails: 1,705 formatting errors in generated Supabase integration files, eight warnings; generated files untouched.
- 45 signed-out route/viewport checks pass with no horizontal overflow or runtime exceptions; mobile/tablet account drawers and Feed/Poetry navigation verified. Real guest join, send, persisted read after reload and logout verified.
- Authorized sessions remain unavailable. Signed-in social/admin screens and mutations are not browser-verified. Missing social proposals, private storage and media provider are unchanged dependencies; no fabricated XP, stories, rewards, transactions or user activity added. Games/wallet remain excluded.
- See yaarzo-neon-redesign-report.md for scope and file list. No SQL, Auth, RLS, storage, integrations, credentials, dependency versions or deployment changed.

## Current real-time continuation — 2026-12-03 (request5139)
- Existing hosted message triggers are enabled, private Broadcast SELECT/INSERT policies are present, and the `supabase_realtime` Postgres Changes publication has no tables. These are read-only configuration observations, not evidence of hosted event delivery.
- Authenticated sends now publish ID/sequence-only hints after a current-target V5 acknowledgment on an already joined private channel. Receiver rendering still requires an authorized V5 read. Hint failure cannot undo persistence; guests retain polling.
- Polling slows only when an authorized read returns a hinted row, not when an untrusted payload merely passes shape validation. Existing reconnect/history/duplicate safeguards remain.
- Current tests and limitations are recorded in `yaarzo-realtime-delivery-report.md`; prior sections below are historical checkpoints, not current verification.
- Two-authenticated-user Lobby/DM testing remains unavailable: the session tool refuses to mint tokens for this user-managed backend. No Auth, RLS, schema, functions, Storage, secrets or deployment changes were made.

## Ready
- The uploaded source had one root, React 19/TanStack Start, the public chat pages, 10 admin content routes plus the admin layout, 46 UI components, four themes, fonts and demo administration. All supplied pages remain active; 12 representative URL checks passed, including `/`, `/chatroom` and the dynamic admin section. Desktop and mobile profile screens render without horizontal overflow.
- Feed, friendships, wallet/XP, games and other social modules were **navigation/demo previews in the ZIP**, not complete production implementations. They remain preserved; this task did not invent a replacement social system or remove those entries.
- Existing Supabase project `eryvhdthinvdhsbmvwyj` remains connected. All 22 public tables have RLS. No migrations, policies, grants, auth/storage configuration, secrets, domains or publication were changed.
- Chat supports rooms, private membership/invitations, room creation, message history and earlier-page loading, pending/failed sends and idempotent retries, replies, editing/deleting, guest sessions, reactions, DMs, read pointers/receipts, presence polling, blocks, profile/privacy settings, reports, moderation dialogs, report review and moderation history. Existing Admin Chat Settings and its audit functions remain restored; other admin screens stay demo-only.
- Public chat actions derive identity from verified auth or a valid HttpOnly guest cookie. Moderation checks caller rank with the authenticated RLS client before privileged execution. Profiles retain their verified room/DM visibility restriction. Service credentials are not imported into UI files.

## Verification
- **Unit/regression tests: 10 passed, 0 failed** across 3 files. Covers routing, deduplication, polling/backoff, approved event validation and the reproduced promise-returning scroll cleanup crash.
- **Live integration checks: 22 passed** with temporary Alice/Bob/Carol identities, using real Supabase and the app UI. Includes own/shared-room/stranger profile visibility; stranger private room/DM denial; two logins; message send/read/reload; editing/reactions; room-owner moderation and ordinary-member denial; mute enforcement; DM history; profile write; offline catch-up; subscription cleanup; reports; block persistence and hiding; logout; no browser runtime exceptions.
- Guest sign-in was separately verified against the real server: session established, composer enabled, presence populated and logout worked. Guest message sending and expiry were not part of the completed live suite.
- Hosted private channels reached joined state and **typing was received between two sessions**. Database-generated message/reaction doorbells were **not observed** by the verification listener. Messages, edits and reactions arrived through the working polling fallback; do not treat that as hosted DB event verification.
- Offline/reconnect catch-up worked, and only the active target and personal subscription remained.
- Temporary test users, private rooms, pair-specific conversations and current-run moderation fixtures were cleaned up; no existing user data was deleted. Read-only verification afterward showed 0 profiles and 0 QA rooms.
- **Automatic typecheck/build: build OK** after final code edits. No manual build/typecheck was run, per platform execution rules; no independent production artifact test is claimed.
- **Changed chat code lint: 0 errors, 1 fast-refresh warning.** Full-project lint was run: **1429 errors, 10 warnings**, overwhelmingly existing imported/generated formatting. That run preceded final formatting of changed chat files; it is not a current full-project pass. Generated files and lint rules were not altered to conceal it.

## Still needed / not deployment-ready
1. Email signup verification with a real inbox; signup UI and provider integration are implemented, but inbox ownership/confirmation was not exercised.
2. Live admin settings mutation/audit and staff report-resolution verification: the database has **0 admins**. No role was created because this requires separate authorization.
3. Hosted database message/reaction event verification; fallback polling remains active.
4. Attachments: the private `chat-attachments` bucket is absent. The existing attachment control stays disabled. Creating a bucket or policies requires separate approval.
5. Full-project imported/generated formatting lint cleanup remains outstanding; it was not safe to claim all QA passed.
6. Leaked-password protection remains a previously reported user-side setting; this task did not change Auth configuration.

## Files changed in this continuation
- Shared screen moved from `src/routes/index.tsx` to `src/components/chat/yaarzo-screen.tsx`; both public routes import it safely.
- Added `chat-tools.tsx`, `chat-safety.tsx` and `realtime-events.ts`.
- Updated chat server functions, session helper, error mapping, client hook and feed/composer controls.
- Added the scrolling lifecycle regression test; expanded chat event tests.
- Formatted changed chat settings helpers; updated AGENTS, roadmap and restoration ledger.

**Status:** supplied code restoration is active, and the completed live flows work; the entire project is not yet deployment-ready. Nothing was deployed or published.

Workflow used: Migrate an external project (archive inspection and capability ledger).
