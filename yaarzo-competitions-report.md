# Yaarzo Competitions hub — report

## 1. Files
Created: `src/components/social/competition-hub.tsx`, `src/lib/social/competitions.ts`, `src/test/competitions.test.tsx`, `src/test/competition-hub.test.tsx`, `db/proposals/08-competition-gamification.sql`, `db/proposals/rollback/08-competition-gamification.rollback.sql`, `db/validation/competition-regressions.sql`.
Modified: `src/components/social/workspace.tsx`, `src/lib/social/contracts.ts`, `src/lib/social/social.server.ts`, `src/lib/social/social.functions.ts`, `src/styles.css`, `db/validation/run-local.sh`, `db/proposals/README.md`, `AGENTS.md`, `roadmap.md`.

## 2. Working now (existing backend, project `eryvhdthinvdhsbmvwyj`)
- Hub layout: header, stats row (XP, level, overall rank), featured banner, filters (All / Live Now / Upcoming / Completed), search, sorting, competition cards with bookmark, right column (profile + level bar, leaderboard Weekly / This Month / All Time, missions, badges).
- Participate / View Result opens the existing competition dialog: one entry per person, voting, winner display.
- Levels are derived from ledger XP only (level L starts at 250·L·(L−1) XP). No second XP system.
- Admins still create, publish, close and calculate results from the Admin area (server-checked).

## 3. Reused
`social_page` (competitions, leaderboard periods, XP), `social_execute` (`submit`, `vote`, `bookmark`, `create`, `publish`, `close`, `calculate-results`), `social_ledger`, `current_user_has_role`.

## 4. Needs proposal 08 (prepared, NOT applied)
Entry XP, 1st–3rd place chosen by an admin with XP awarded once, configurable rewards, participant cap, featured flag, rules, streaks, badges, missions, My Participations, participant counts, wins.
The app already calls `social_competition_progress`; while it is absent these areas show as locked or "—", never as invented values. They switch on by themselves once the proposal is applied.

## 5. Security
- XP amounts come only from admin-set settings in the database; the client contract rejects any XP or winner field.
- Duplicate rewards blocked by unique ledger `event_key`s; results finalize once; rewards lock after results.
- New tables: RLS on, read-only grants, no client writes. Admin functions check `current_user_has_role('admin')`.

## 6. Verification
- 162 app tests pass (20 new), typecheck clean, changed-file lint clean, build OK.
- Proposal 08 + rollback pass 18 new checks on the disposable local database (82 checks in total); hosted database not touched.
- Browser: signed-out Competitions page at 1280 and 390 wide, no overflow or errors. The signed-in hub was verified by rendered tests only, not in a real signed-in browser.

## 7. Limitations
- The live database has 0 competitions, so the hub is empty until an admin creates one.
- No thumbnails/banners (social media uploads are not enabled); cards use category icons.
- Create Competition and the winner-picking screen are not in the hub yet; creation stays in the Admin area, and picking 1st–3rd needs proposal 08 plus a small admin screen.
- Image/audio entries are not supported; entries are text.
- "Join" XP is merged into entry XP: joining without an entry is not a recorded action.
- Rank shows "30+" when you are outside the top 30.
- Top-bar XP/level/notifications are unchanged from the shared Yaarzo header.
