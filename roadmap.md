# Roadmap

## Chatrooms-first entry (input2862)
- [x] Inspect existing provider, routes, account forms and secure logout; preserve server authorization and valid deep links.
- [x] Add session-verified public entry redirects and reuse existing forms on a public account page; Chatrooms guest menus offer Create account, not Sign In.
- [x] Clear private queries on logout and replace navigation with the public homepage; preserve guest exit behavior.
- [x] Final suite: 210 tests pass across 40 files; automatic compilation clean; changed-file lint has 0 errors and 2 existing fast-refresh warnings. Desktop/mobile public account navigation and guest send/reload/delete/exit pass; exact files and limits in yaarzo-chatrooms-entry-report.md.
- [ ] Live registered login/signup email completion, logout/back/refresh and messaging verification — requires an authorized registered session and inbox access; no accounts or credentials created on the owner's behalf.

## Authenticated real-time delivery (request5139)
- [x] Inspect existing V5 Broadcast subscriptions and hosted delivery configuration without changing infrastructure; private policies and enabled trigger confirmed, Postgres Changes publication empty.
- [x] Implement safe post-acknowledgment private hints and authorized-read delivery evidence with room/DM regression tests; preserve social/admin modules.
- [x] Record current test results and evidence in yaarzo-realtime-delivery-report.md; no new authenticated latency measurements claimed.
- [ ] Two-authenticated-user Lobby/DM WebSocket delivery and p50/p95 verification — blocked because the user-managed backend cannot supply authorized test sessions; provider trigger-delivery diagnosis remains unverified.

## Chat performance (context6580 / hub_prompt1594)
- [x] Optimize authorized event refreshes, adaptive fallback, receipts, channel lifecycle and sending without changing social/admin screens or protected infrastructure.
- [x] Run focused/full tests and current preview checks; 118 tests pass, changed-source lint clean, automatic build OK; measured real two-guest latency and local merge/request counts.
- [x] Record measured results and approval-only recommendations in yaarzo-chat-performance-report.md and db/proposals/06-chat-performance-review.md; display/delivery targets are not established.
- [ ] Registered-user lobby/DM WebSocket latency and provider/Presence/multi-tab verification — blocked by unavailable authorized sessions on the user-managed backend; infrastructure changes require separate approval.

- [x] Load security scan results and fix the selected issues
  - [x] RLS tautology on `profiles` — replaced `USING (true)` with a scoped predicate (own profile, staff, shared room, DM partner); verified with a live test and a re-scan
  - [x] Leaked-password protection (`password_hibp_enabled`) — reported to the user; must be switched on by hand in the Supabase dashboard, cannot be changed from here
- [x] Check the reported TypeScript errors against this project — none of them come from this codebase (`src/App.tsx`, `src/main.tsx`, `src/pages/*` do not exist; `src/lib/utils.ts` line 2 is an import; `PropsWithChildren` appears nowhere; build is clean)

## Yaarzo restoration + Chat V5 wiring
- [x] Restore the original Yaarzo app (chat screen, themes, admin console, chat settings) from the uploaded archive
- [x] Wire chat to V5: rooms, history, sending with retry, guests, presence, DMs, reactions, read pointers, reports, blocks
- [x] Private topic subscriptions, typing, event handlers and polling fallback — hosted typing verified; database message/reaction doorbells remain unverified
- [ ] Image attachments — needs the private `chat-attachments` storage bucket (not created; storage changes need approval)
- [x] Room moderation tools — owner mute verified; database validates rank and target
- [ ] Turn on Leaked password protection in Supabase (user)

## Resume request (prompt4709)
- [x] Finish profile/settings, membership, moderation, message editing/replies/history and live event wiring without changing database configuration
- [x] Verify Supabase login, guest sign-in, private access and chat with real inputs — 22 live checks passed
- [x] Run tests and lint; check automatic typecheck/build results; report exact limitations
  - 10 unit/regression tests passed; automatic build/typecheck OK; changed chat lint has 0 errors and 1 warning
  - Full-project lint still reports imported/generated formatting errors; not weakened or suppressed
- [ ] Live Admin Settings write/audit verification — no admin account exists; creating roles requires separate authorization
- [ ] Email signup confirmation — requires a real inbox owner to complete verification
- [ ] Hosted database message/reaction doorbell delivery — not observed; safe polling works

## Final closure (task9709)
- [x] Finish recovery form and callback isolation; verified real unconfirmed rejection and confirmed login; 18 tests pass
- [ ] Email delivery, clicked confirmation callback and real password recovery — inbox address supplied; inspect account confirmation state and continue without changing existing profiles or Auth settings
- [x] Verify anonymous and normal-user direct admin requests are rejected; normal-user controls remain read-only
- [ ] Authorized admin/moderator settings and audit tests — no role rows exist; role assignment requires approval
- [x] Retest hosted typing, private chats, duplicates, reconnect/polling and cleanup — 22 live regressions pass
- [ ] Hosted database message/reaction broadcasts — joined subscriptions but no events observed; infrastructure investigation/change awaits approval
- [x] Inspect attachment contracts and storage — no buckets or storage policies exist; exact requirements in closure checkpoint
- [ ] Attachment upload/association/retrieval — private storage and policy setup need approval first
- [x] Fix all editable lint errors; editable-source check returns 0 errors, 8 existing warnings
- [ ] Full lint — 1,215 generated-integration formatting errors; cannot edit generated files or suppress rules
- [x] Record regressions, automatic build result and exact continuation checkpoint in yaarzo-closure-checkpoint.md

## Confirmation follow-up
- [x] Keep existing profiles unchanged, as requested
- [x] Check supplied inbox account state — no account exists for the supplied address; existing profiles untouched
- [ ] Complete real email confirmation — inbox owner must create an account with their own password through My profile → Sign up, then click the received confirmation link; no account or credentials created on their behalf
- [x] Check reported main/pages errors — these paths do not exist in this TanStack project; no source change justified

## Autonomous completion (query2319 / request2255)
- [x] Independent attachment application code and queue completed; delivery requires private storage and approved policies, destructive cleanup requires atomic infrastructure.
- [x] Session/realtime race and failure regressions pass in the current full suite; polling and server-derived identity preserved. Hosted event delivery remains a separate open dependency.
- [ ] Current authorized signed-in/admin/moderator checks — no current session can be minted for the user-managed backend; no account/role or Auth changes authorized.
- [x] Current full tests, changed-source lint and automatic preview checks completed; live signed-in checks are explicitly blocked, not claimed; see yaarzo-module-completion.md.

## Yaarzo 2.0 import (request2720)
- [x] Import newer archive code (social modules, room management, chat safety fences, image queue); 81 tests pass, build OK
- [ ] Apply reviewed proposals in db/proposals (01 social, 02 attachment policies, 03 room management, 04 admin catalog, 05 global roles) — needs your approval
- [ ] Create private chat-attachments bucket — needs approval
- [ ] Live Arena authorized transport — requires an external provider; games/coins are excluded, payments/subscriptions stay disabled

## Remove games + continue (prompt3857)
- [x] Remove Ludo/Snakes & Ladders, Games section, nav link, game kind, multiplayer adapter (code and unapplied proposals)
- [x] Coins removed from contracts, screens, admin menu, demo data and proposals; XP kept (request9180)
- [ ] Social, admin catalog, room management, roles and attachments persistence — awaiting approval of db/proposals and storage bucket

## Existing-module completion (task3377)
- [x] Complete social form feedback, sharing, confirmations, comment/reply states, profile and XP workflows; pending persistence remains unavailable.
- [x] Complete admin form validation, loaded-page staff/report search, unavailable/error states, member search and catalog feedback without infrastructure changes.
- [x] Improve image queue error recovery and preview controls; preserve account/target isolation; private storage still required.
- [x] Full suite: 100 tests pass; changed-source lint: zero errors/warnings; automatic build/typecheck OK; 15 signed-out browser route/viewport checks pass. Current-account sign-in unavailable on this user-managed backend, so signed-in workflows are not browser-verified.
- [ ] Real social/admin writes and image delivery — blocked by unapplied proposals 01–05, private storage, and an authorized session.
- [ ] Atomic draft-byte cleanup — blocked by separately approved infrastructure; no destructive cleanup enabled.

## Platform-wide dark-neon redesign (task5952)
- [x] Apply shared dark-only tokens, navigation, social page treatments, chat, account forms and administration styling without service changes.
- [x] Verify 127 existing tests, changed-source lint (0 errors/1 existing warning), automatic build OK, 45 desktop/mobile signed-out route checks, account drawers, navigation and real guest send/reload/logout. Full lint remains blocked by 1,705 generated-integration formatting errors.
- [x] Record modified sections, preserved functionality and verification limits in the completion ledger and redesign report; no deployment.
- [ ] Signed-in social/admin visual and action verification — authorized sessions cannot be minted for the user-managed backend; social proposals/private storage remain unapplied.

## Feed reference match + scan review (task6287)
- [x] Match supported Feed layout to reference: compact welcome, composer/filter bands, three-column layout and data-backed supporting widgets; retain no-games/no-wallet constraints.
- [x] Review current storage findings read-only: private bucket exists, reads join caller-RLS-protected attachment/message rows, uploads bind u/<auth.uid>/ paths; findings retained pending authorized live access tests. No storage/schema/Auth changes permitted by latest brief.
- [x] Verify 1365×768 reference-size, 1036×551 tablet and 390×844 mobile screenshots, composer/account/notifications/highlights controls; 127 tests pass, changed-source lint clean, automatic build OK. Record differences in yaarzo-feed-reference-report.md.
- [ ] Full signed-in Feed/widget/post verification — authorized sessions unavailable on user-managed backend.
- [ ] Storage warning resolution and real unrelated-user download/upload tests — protected policy changes prohibited by latest brief; authorized test sessions unavailable.
- [ ] Leaked-password protection — requires the owner to enable the Supabase dashboard setting.

## Poetry Background Gallery (instruction7029)
- [x] Add 25 code-drawn poetry wallpapers (SVG data URIs, no AI images, no binary files, no buckets) with the exact required category counts.
- [x] Build the background gallery (filters, No background, glowing selection) and the live poetry preview; wire both into the poetry surfaces.
- [x] Verify persistence honestly: the poem record has no background field, so publishing is unchanged and the needed schema change is documented, not applied.
- [x] 142 tests pass (12 new), TypeScript clean, changed-file lint clean, build OK, all 25 scenes and preview cards browser-inspected.
- [ ] Store the chosen background with the poem — needs the documented `social_entries` change approved; cards already render a stored id.
- [ ] Signed-in poetry dialog verification — no authorized session can be minted for this user-managed backend.

## Competitions hub (context7650)
- [x] Hub UI on existing data: stats, featured, filters, search, sort, cards, leaderboard, level bar; participation through the existing dialog.
- [x] Proposal 08 + rollback written and passing 18 local fixture checks; app reads `social_competition_progress` and stays locked while absent.
- [x] 162 tests pass, typecheck/lint clean, build OK, signed-out desktop/mobile browser check.
- [ ] Apply proposal 08 — needs owner approval.
- [x] Admin screen for competition settings and picking 1st–3rd — application controls complete and locked until proposal 08 is approved.
- [ ] Signed-in browser verification of the hub — no authorized session available.

## Proposal 08 corrections (hub_prompt8020)
- [x] Cap race: competition row lock in the entry guard; parallel-session tests (burst, overlapping transactions, duplicate person).
- [x] One result model: votes (existing action, unchanged pick) or manual (admin 1st-3rd); finalize once; winner XP once.
- [x] Entry types text/poetry enforced in the database; image/audio rejected.
- [x] Settings lock by state, for every writer; dates/community locked once an entry exists.
- [x] Badges from verified records only; storyteller removed; duplicates impossible; history kept.
- [x] Rollback: preserve file, refusal without archive, catalog identical to pre-08 snapshot on the fixture.
- [x] Local fixture: 90 rule checks + 5 parallel-session checks + 7 rollback checks pass; 164 app tests pass.
- [ ] Apply proposal 08 — needs owner approval, after a staging-copy check of hosted roles and RLS.
- [ ] Admin screen for competition settings and picking 1st-3rd — after approval.

## Proposal 08 revision 3 (input4376)
- [x] Entry reward trigger validates competition, published status and owner = author before any XP or badge.
- [x] Participant identity: duplicates checked on owner rows and authors; NULL/mismatched authors and direct writes covered; cap lock unchanged.
- [x] Preserve/rollback: stored maintenance lock, two-way archive comparison, release file, no silent discard.
- [x] Local fixture run: see `db/proposals/08-competition-gamification.changes.md` (Evidence) for commands.
- [ ] Staging-copy check of hosted roles, RLS and trigger order — needs a staging copy from the owner.

## Proposal 08 revision 4 (prompt4006)
- [x] Owner row of a competition entry cannot be deleted or truncated away, for every writer; other owner rows, the entry cascade and withdrawal unchanged.
- [x] Local disposable run exit 0: 148 rule checks, 16 parallel-session checks, preserve/rollback and catalog restore; both new safeguards fail the run when removed.
- [ ] Apply proposal 08 — needs owner approval, after a staging-copy check of hosted roles and RLS. Nothing hosted was touched.
- [x] Review collection corrected (prompt127hub1095): Revision 4 set relabelled in every file, re-run exit 0, checksums refreshed; Revision 3 copies renamed as superseded.

## Snake & Ladder separate-deployment compatibility audit
- [x] Verify Yaarzo project configuration, Auth/profile identity and XP contracts from source only; no SQL or hosted changes.
- [x] Record Snake & Ladder as the sole game exception; all other games and coins remain excluded.
- [x] Audit the planned games.yaarzo.com boundary: separate code/routes/assets, origin-scoped sessions, profile visibility and the missing ordinary-player XP settlement contract.
- [ ] Obtain only the listed game interface details or narrowly scoped source access separately if needed; never merge the game into the main repository.
- [ ] Complete exact player mapping, required tables and settlement review after game-side evidence; audit remains read-only.

## Chat performance and feature sprint (request6410)
- [x] Add scoped INSERT/UPDATE wake-ups without weakening V5 reads, reactions, guests, or fallback; publication remains approval-only and Broadcast hints stay redundant.
- [x] Audit broader attachments against hosted V5; add safe type-aware rendering without accepting unsupported uploads. Private 5MiB image bucket confirmed present; no Storage changes.
- [x] Add cursor-aware emoji insertion and session/target/query-fenced V5 history search with bounded scans and older-history continuation.
- [x] Document approval-only publication, attachment and disappearing-message dependencies in proposal 09; no V5 contracts changed or destructive cleanup enabled.
- [x] Run regressions and real guest chat/search/emoji checks; 185 tests pass. Real guest send, persisted reload, history search, missing query, deletion exclusion and sign-out verified; mobile has no horizontal overflow. See yaarzo-chat-sprint-report.md.
- [ ] Enable and benchmark hosted CDC — blocked by separate publication approval and two authorized registered-user sessions; guests have no CDC identity and retain polling.
- [ ] Enable 50MB video/audio/document sends — blocked by the unchanged image-only V5 contract and separately approved secure association/storage changes.
- [ ] Enable room disappearing timers — blocked by missing expiry/read/setting interfaces and separate infrastructure approval; current control is honestly unavailable.

## Public landing page (message7102)
- [x] Inspect uploaded HTML, current routes, SEO, account forms and existing integration boundaries.
- [x] Recreate the dark-neon reference with scoped styles, honest preview content and real feature links; existing account forms handle sign-in/signup.
- [x] Verify metadata, account navigation, desktop/mobile layouts and existing regression suite: 185 tests pass, changed-file lint clean, automatic build OK; desktop and 693/390/320px browser checks pass. Registered-user actions remain unverified; no infrastructure or deployment changes.

## Premium homepage + Branding / Logo Settings (hub_prompt1370)
- [x] Inspect admin role checks/catalog/storage; hosted catalog RPCs absent and only private chat attachment storage exists.
- [x] Polish existing landing sections with cinematic glass styling and centralize supported brand locations without changing app behavior.
- [x] Add server-verified administrator-only local logo preview; global saving/restoring remain disabled until separately approved infrastructure exists.
- [x] Supplied Glossy 3D Yaarzo Logo.png; shared default uses the uploaded image and the browser-tab icon uses a padded square copy.
- [ ] Approve branding persistence and logo-only storage — existing chat storage is not a public branding mechanism.
- [x] Verify logo validation, administrator denial, previews, layouts and regressions: 198 tests pass, changed-file lint clean, automatic build OK, desktop and 693/390/320px browser checks pass. Registered-admin uploads and global save/restore remain blocked; details in yaarzo-premium-branding-report.md.

## Chatroom full-width mobile layout (context5404)
- [x] Compact shared header, remove duplicate chat navigation toggle, and let messages/composer fill the flexible parent.
- [x] Mobile/tablet overlays reserve no sidebar width; viewport height and safe-area insets protect the composer.
- [x] All eight requested widths and all sidebar states pass; real guest send/reload, wrapping, full-width history, own deletion, sign-out and reduced-height composer checked. 198 tests pass; build and changed-file lint clean. Full-project lint remains blocked by unrelated existing violations (including generated files); physical mobile keyboard and registered-user actions remain unverified.

## Social login provider management (task9511)
- [x] Read actual external Supabase Auth provider flags; all four disabled at inspection.
- [x] Add admin-only Settings → Authentication → Social Login Providers, callback copying, setup guidance and real status rechecks.
- [x] Integrate real enabled flags and rechecked OAuth initiation into existing login/signup, retaining existing identities and Chatrooms-first routing.
- [x] Verify 220 tests across 43 files, compilation, changed-file lint (zero errors; one existing warning), desktop/mobile account/admin-denial and guest-account browser checks.
- [ ] In-app credential saving/enable-disable and configuration audit — requires an approved secure Supabase management connection; no production secrets or configuration changes authorized.
- [ ] Verify actual provider credentials, OAuth callbacks and returning-user linking — needs external provider-console configuration and authorized accounts.

## Icon themes and admin defaults (request3658)
- [x] Replace old theme selectors with one Sun/Moon icon in each main landing/application header; central light/dark palette covers social pages, Chatrooms and account screens.
- [x] Add Settings → Appearance → Theme Settings, secured saves into existing social_configuration; no schema, RLS or secrets changes.
- [x] Persist visitor/guest preference in non-secret cookies and registered application preference in existing social_preferences; preserve independent registered/public selections and merge unrelated settings safely.
- [x] Server-render public preference/default and defer registered content until its scoped preference resolves; preserve chat dimensions, drawers and logo.
- [x] Browser checks at 1280/390/320 verify one icon, both modes, refresh, guest navigation, no old selector/overflow/page errors and signed-out admin denial. 237 tests / 48 files passed; compilation clean, changed-file lint zero errors.
- [ ] Live administrator save and registered-account cross-device checks — require an authorized external Supabase session; no live records were changed for testing.

## Visible guest entry and merged mobile header (hub_prompt5369 / request2420)
- [x] Add direct Continue as Guest landing links and merge mobile room name/count with existing navigation/account controls; secondary room switching and tools use a popover.
- [x] Track visual viewport offset and preserve history position on resize without altering authorization or transport.
- [x] Desktop and six phone widths pass visible guest entry, lobby selection, compact header, drawers/account/options and no overflow; real guest join/end and reduced-height composer/older-read position pass. Before/after screenshots captured; full regression suite passes.
- [ ] Physical Android keyboard and live registered-account verification — require a device and an authorized account session.

## Seven original BooBubble chat themes (instruction5794 / instruction3015)
- [x] Inspect Yaarzo theme state, authenticated preference merge, profile/chat settings and reference repository access.
- [ ] Extract exact original theme keys/descriptions/colors/style/icon behavior — blocked by inaccessible GitHub repository (404); requested ZIP or named source files and seed records.
- [ ] Confirm target: current React V5 Chatrooms or separately supplied Grupo integration; no Grupo implementation found in current source.
- [ ] Implement synchronized selection, seven scoped visual themes, existing preference persistence and verified admin management after reference/target evidence arrives; no hosted infrastructure or deployment authorized.
- [ ] Verify seven rendered chatroom previews, mobile/desktop, reload, guest and authorized registered workflows.

## Separate favicon setting (section 7)
- [x] Admin Panel → Settings → Branding → Favicon: upload (PNG/ICO/SVG, saved as a validated 48px PNG), active and new previews, save, remove/restore default; admin-verified on the server.
- [x] Browser-tab icon loads from the saved setting with a versioned address; default is the neutral Yaarzo mark, no longer a copy of the logo. No schema, policy or bucket setting changed.
- [ ] Live admin upload/change/remove in a real browser tab — needs an authorized administrator session.
- [ ] "Landing-page authentication changes" (sections 1–6 of the same brief) — not received; only section 7 was sent.
- [x] Chat attachment read rule (security finding): read-only check shows access is already limited indirectly by chat message rules; proposal 10 (remove the unused direct read rule) and rollback written for review.
- [ ] Apply proposal 10 — waiting on the owner's approval after reviewing the SQL; not executed.

## Notification tab icon
- [x] Red tab icon while the signed-in account has unread notifications in switched-on categories; normal icon otherwise and after logout.
- [ ] Confirm with a real signed-in account in a browser tab (needs a test login).
- [ ] Lobby and @mention notifications: no such notification records exist yet; live push for stored notifications needs separately approved database changes.

- [x] Landing: two entry buttons (Join Yaarzo, Login) opening one popup with Login, Continue as Guest and Create Account; verified in browser at 1280/360/320 incl. a real guest join. Real login/registration submit not exercised (no test account).
- [x] Guest permissions: restricted-action message and Join Yaarzo / Login entry points on Feed and Poetry; guest social writes already refused by the server.
- [ ] Guest read-only Feed and Poetry: waits on owner approval of `db/proposals/11-guest-social-read.sql` (12 local fixture checks pass; nothing applied). After approval: server read path for guests and read-only views.
- [ ] Guest DMs and guest message reactions: the live chat stores both against registered accounts only; needs a separately approved database change.

## XP audit and application completion (context7386)
- [x] Read live ledger totals, UUID linkage, award functions, grants/RLS and duplicate constraints without writes.
- [x] Fix safe XP/level/progress displays, unavailable fallback and period leaderboard consistency.
- [x] Add regressions and run full tests, platform compilation and desktop/mobile browser checks; real signed-in flows remain blocked.
- [x] Record exact findings, files and verification limits in yaarzo-xp-audit-report.md.
- [ ] Hosted nonzero XP, activity awards, duplicate/failed writes and account-switch verification — requires an authorized account; no test rewards or production corrections permitted.
- [ ] Automatic competition XP — awaits separately approved existing proposal 08; Feed/Poetry/chat/community rewards have no established live amounts and cannot be invented.

## XP earning integration (task4896)
- [x] Audit existing social/chat activities and original briefs; only Proposal 08 has numeric activity rewards. Competition join is merged into entry XP, not awarded separately.
- [x] Add authenticated admin reward configuration and real-entry manual finalization through the existing Proposal 08 contracts; no browser ledger writes or service-role path.
- [x] Preserve stored ten-like mission XP in the progress DTO and refresh identity-scoped XP queries only after acknowledged writes.
- [x] Verify 325 application tests, full disposable Proposal 08 validation, compilation, changed-new-file lint and signed-out desktop/mobile browser denial; details in yaarzo-xp-earning-report.md.
- [ ] Apply Proposal 08 and verify hosted admin/member success, failure, duplicates and account switching — separate approval, staging review and authorized sessions required.
- [ ] Feed/Poetry/chat/community/daily-login XP — waits for explicit approved amounts and eligibility rules; no migration or award invented.

## Yaarzo multiplayer completion (query4048; supersedes earlier activation blockers)
- [x] Apply authorized Proposal 12 and the security correction to the existing Yaarzo Supabase project; protect all four tables, private snapshots, own history and caller-scoped leaderboards. No existing user data deleted; Proposals 08/10/11 untouched.
- [x] Replace unlicensed TurnUp engines/helpers/palette/RNG and board data with independent four-game rules and original Yaarzo board data; reuse existing identity/DTO contracts and preserve XP separation.
- [x] Preserve private friend invitations, room/version/retry/transport fences, receiver privacy, atomic results and recovery; add strict service type-checks, health/shutdown and credential-free hosting configurations.
- [x] Verify 339 app tests, 46 engine/socket/health tests, all four complete legal simulations, 17 local SQL assertions plus rejection/rollback checks, live read-only API access checks, service startup/refusals, zero multiplayer linter findings, production bundles and desktop/supplied/mobile browser checks. Details in yaarzo-multiplayer-report.md.
- [x] Prepare non-root container, exact-origin host variables and optional Render/loopback Compose configurations; registry tags, official fields, YAML syntax and exact isolated container install/type-check/bundle checked. No host account or deployment fabricated.
- [ ] Deploy to an authorized long-running HTTPS host and configure the real public multiplayer origin — waits on a connected hosting account/host access. No Docker runtime or hosting connection is available here.
- [ ] Verify real registered-account hosted matches, persisted results/history/rank updates, isolation, restart and concurrent hosts — waits on that host and actual authorized sessions. Lovable cannot mint sessions for this user-managed Supabase backend.

## Eight-theme Chatroom visual redesign (prompt127hub6862)
- [x] Inspect all eight current keys, selectors, preference persistence, responsive panels, message/member/composer markup and existing scoped theme styles; reported `src/pages/NotFound.tsx` is absent.
- [x] Add eight distinct layout identities and theme-specific room lists, headers, navigation, messages, members and composer treatments while preserving the existing chat engine, routes, permissions and data flows.
- [x] Isolate the new presentation in a chatroom-only stylesheet loaded after existing tokens; no generated images, proprietary assets, backend, database, deployment or unrelated page changes.
- [x] 339 tests pass; all eight themes checked in a real guest chatroom at 1280 and 390px plus 320px overflow, persistence across refresh, room/member/search/composer controls and no theme leak onto Games. Fixed a refresh mismatch (saved theme read during server render) and removed a duplicate tab-icon badge that requested a missing /favicon.ico.
- [ ] Signed-in send/receive under each theme — needs an authorized registered account.
