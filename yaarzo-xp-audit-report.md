# Yaarzo XP audit and application corrections

## Result and evidence
Read-only hosted queries on 17 December 2026 found **0 social_ledger rows**, 5 profiles, 7 published poems and 4 published posts. The zero XP shown for these accounts is supported by stored data, not evidence of a failed total calculation. No XP was reset, awarded, backfilled or deleted during this task.

The reported `src/pages/Index.tsx(11,11)` path does not exist in this TanStack project. No substitute page was created. The attached XP implementation brief was the work target.

## Activity → persistence → UUID → totals → levels → UI
- Hosted `public.social_execute` is the only public/chat-private function found inserting into `public.social_ledger`. Its `adjust-xp` branch is administrator-only, validates a real target profile UUID, locks the target balance, refuses a negative balance, inserts a ledger row, then stores the request acknowledgment in the same transaction.
- Hosted Feed/Poetry create, comment, like, community join and competition result actions do **not** award XP. No established live reward amounts exist for these activities. It would be incorrect to invent automatic awards.
- Proposal 08 contains the existing reviewed competition entry, mission and placement award design. Hosted `social_competition_progress`, `social_competition_settings` and `social_competition_results` are absent. This task did not apply or revise proposal 08. No game implementation lives in this app; Snake & Ladder is a separate deployment and its settlement cannot be verified here.
- Ledger `user_id` and `actor_id` reference `profiles.id`. Read-only queries found no orphaned ledger rows, negative balances or duplicated event groups (all vacuous for the empty ledger). Existing unique constraints protect `event_key` and `(actor_id,user_id,currency,request_id)`. The 26 stored social requests have no duplicated `(actor_id,request_id)` groups.
- Ledger reads are granted to authenticated/service-role, not anon. RLS is enabled: ordinary readers get their own history, platform admins can read history for administration. Profile visibility is caller-scoped. `social_visible_xp` verifies profile visibility before aggregating XP and returns no history.
- Hosted `social_page` uses stored ledger totals for the caller, visible-profile totals for ranking, stable XP/name/UUID order and 30-row pagination. Weekly/monthly ranking uses recent XP, not lifetime XP. This scoped leaderboard is **not** an all-members public leaderboard; widening it would require an explicitly reviewed privacy decision.

## Confirmed application defects corrected
1. `PremiumProfile` hid zero-XP levels and used a conflicting linear `1 + floor(XP / 500)` formula. It now uses the established shared quadratic progression.
2. My Profile, social member cards, chat account/roster/selected-member cards and XP history lacked consistent level/progress displays. Added shared full and compact presentations using real fetched totals.
3. Missing-social-service profile fallback hardcoded XP to zero. It now uses existing caller-scoped `social_visible_xp`, sets the profile and caller total, and refuses unavailable totals instead of fabricating zero.
4. Weekly/monthly leaderboards derived levels from period XP. They now keep period XP for ranking and fetch lifetime totals for levels, without changing server order or pagination. Competition leaderboard has the same correction.
5. XP leaderboard display could substitute trending activity for XP. It now explicitly distinguishes activity-ranked and XP-ranked lists.
6. High totals caused a linear loop through all levels. The same established threshold `250 × L × (L−1)` is inverted, with boundary correction; nonfinite inputs are guarded.

## Security and refresh behavior
New `getVisibleXp` uses existing Supabase authentication middleware, verified caller client, private/no-store response, UUID validation and at most 30 targets per call. It never uses service-role data access. Existing profile visibility RPC remains the authorization authority. Inaccessible/error totals return unavailable, not zero. Queries include auth identity, revision and targets, are invalidated by existing social action acknowledgments, refresh on focus and every 60 seconds while active. Chat sends do not award XP and no transport or message-receive loop was changed. Cross-account isolation was exercised in a component test, not established by hosted-account browser testing.

## Verification
- Full regression suite: **311 tests across 57 files passed** after the UI/service changes. A final rerun is recorded in the closing result.
- New tests: UUID-bound totals, deduplicated reads, inaccessible/missing/malformed totals, bounded four-request concurrency, period/lifetime distinction, all-time no-extra-query behavior, true profile fallback, zero/boundary/high XP, shared compact/full levels, cache refresh and identity transition isolation.
- Existing regressions: failed XP adjustment retains draft and reuses the request ID; social failed writes remain unacknowledged; profile and XP history rendering now exercised.
- Browser: actual signed-out profile, leaderboard, XP Activity and competition routes checked at 1280×1800 and 390×844: account-required message, no fabricated XP progress and no horizontal overflow.
- Browser: actual shared XP presentation rendered in an isolated temporary fixture with **synthetic** totals 0, 5,250 and 1,000,000 plus unavailable state at both widths. Screenshots inspected; levels 1/5/63 and progress 0/10/74 percent verified. This is not a logged-in product flow or hosted-data proof.
- New-file lint: 0 errors; one fast-refresh warning for exporting the hook and component together. No lint configuration weakened.
- Platform compilation logs: build OK after application changes. No deployment performed.

## Not verified / remaining work
- Existing users with nonzero XP: no such stored rows currently exist.
- Real registered-account profile/chat/leaderboard, authorized admin XP write, successful/duplicate/failed hosted awards, logout/login persistence, unrelated-user history refusal: no authorized session can be minted for the user-managed Supabase backend. No account, role or test award was created.
- SQL uniqueness and transaction flow were inspected; no new SQL write tests were run against hosting or locally in this task. Unit tests are not claimed as hosted security verification.
- Automatic competition awards require separate approval/testing of existing proposal 08. Feed/Poetry/chat/community automatic XP requires approved reward-rule evidence first; no new SQL/rollback was authored because there is no confirmed missing-read policy, schema defect or established reward configuration to implement safely.
- The separate game deployment and its XP contract remain outside this app.
- Unrelated existing image-resource 404 appears on one signed-out route; no XP/runtime page error occurred. Image work was outside this requirement.

## Exact changed/new files
- `src/lib/social/xp.server.ts` — caller-scoped existing XP RPC reads.
- `src/lib/social/xp.functions.ts` — authenticated validated read endpoint.
- `src/lib/social/social.server.ts` — truthful fallback and lifetime leaderboard enrichment.
- `src/lib/social/contracts.ts` — optional lifetime total distinct from ranking XP.
- `src/lib/social/competitions.ts` — performant established progression calculation.
- `src/components/social/xp-summary.tsx` — shared XP, level, next threshold and progress.
- `src/components/social/member-xp.tsx` — identity/revision-scoped chat XP reads.
- `src/components/social/workspace.tsx` — profiles, leaderboard and existing history display.
- `src/components/social/competition-hub.tsx` — period ranking with lifetime level.
- `src/components/chat/chat-parts.tsx` — account and roster XP.
- `src/components/chat/yaarzo-screen.tsx` — selected-member XP.
- `src/components/chat/premium-panels.tsx` — corrected self-profile levels and zero state.
- `src/test/xp-server.test.ts` — server-boundary regressions.
- `src/test/xp-display.test.tsx` — established levels/progress regressions.
- `src/test/member-xp.test.tsx` — refresh/account isolation regressions.
- `src/test/social-workflows.test.tsx` — profile/history regressions.
- `src/test/chatroom-members.test.tsx` — roster integration coverage.
- `src/test/chatrooms-account.test.tsx` — isolate unrelated account-form test dependency.
- `roadmap.md` — current XP work and blocked verification.
- `yaarzo-xp-audit-report.md` — this audit and verification ledger.

Project memory updated separately with the owner's one-ledger/preserve-rewards requirement. Generated integration files, SQL proposals (including 10 and 11), migrations, RLS, storage, secrets and production settings were untouched.
