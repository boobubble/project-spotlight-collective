# Yaarzo all-four-game integration

## Result

Games is in existing Yaarzo navigation at `/games`. Ludo, UNO, Monopoly and Snakes & Ladders have authoritative engines, playable action surfaces, live scoreboard DTOs and match finalization. Existing Yaarzo account UUIDs and profile names are reused; no second users, XP awards, wallet or currency were introduced.

The live application is intentionally locked where persistence/transport is unavailable. This is not a claim that hosted multiplayer is running. No production SQL, storage, RLS, settings, secrets or deployment was changed; Proposals 08, 10 and 11 were not edited or executed. The reported `src/main.tsx` and `src/pages/Index.tsx` paths do not exist in this TanStack application; current compilation is clean. The `selectedId` error does not match the files in this project.

## Files

- `src/routes/games.tsx`: Games URL search state and page metadata.
- `src/components/chat/yaarzo-screen.tsx`: Games navigation and existing shell integration only.
- `src/components/games/games-hub.tsx`: account-only create/join/invite, live scores, history, global/friends/game filters, pagination, unavailable feedback.
- `src/components/games/game-board.tsx`: code-only boards, wheel/pinch zoom, Ludo token moves, UNO hand/color/draw/call/challenge, Monopoly property/auction/trade/jail/debt actions, Snakes & Ladders rolls.
- `src/lib/games/contracts.ts`, `use-multiplayer.ts`, `monopoly-board.ts`: validated DTOs/commands, account-fenced acknowledgments, stable retry keys and board presentation data.
- `src/lib/games/recovery.ts`: selected-room/version acceptance and original-version retry identity; `src/test/game-recovery.test.ts` and `src/test/use-multiplayer.test.tsx` cover late events and account/target transitions.
- `src/lib/games/games.functions.ts`, `games.server.ts`: caller-authenticated, validated records; no privileged browser reads.
- `services/multiplayer/src/core.ts`, `store.ts`, `runtime.ts`, `server.ts`: isolated authoritative runtime; verified Supabase identity; hashed targeted invitations; persisted latest connection ownership; row/version/idempotent atomic commits; private views.
- `services/multiplayer/src/engine/interfaces.ts`: retain authoritative history length after reload.
- `db/proposals/12-yaarzo-multiplayer.sql`, `db/proposals/rollback/12-yaarzo-multiplayer.rollback.sql`: review-only versioned persistence; no hosted application. Empty-only rollback refuses any stored game data.
- `db/validation/multiplayer.sh`, `multiplayer-regressions.sql`: disposable Unix-socket-only fixture.
- `src/test/game-board.test.tsx`, `games-contracts.test.ts`, `services/multiplayer/src/core.test.ts`, `runtime.test.ts`: retained regressions.
- `services/multiplayer/README.md`, `.lovable/reviews/turnup-integration-audit.md`, roadmap and migration ledger: operating requirements and current evidence.
- `src/routeTree.gen.ts` was regenerated automatically by the router, never edited manually.

## Verification

- 29 Bun tests pass: four-engine turns, current active state, legal actions, winning moves, correct placements, six-player Ludo geometry, UNO privacy, invitation target/expiry/reuse and four-game real-socket synchronization/replay/supersession/cross-instance resume, runtime restart with retained fixture and delayed old-room subscription rejection. Unsupported bot starts are rejected rather than leaving a game stalled.
- 339 Vitest tests pass across 63 files, including each game's action controls and existing Yaarzo regressions. New regressions exercise same-account room switching without reconnect, late acknowledgments/events, identity transitions, and retry reuse after an unacknowledged live-version advance.
- Proposal 12 disposable PostgreSQL fixture passes 14 explicit assertions, plus failure checks for replaced transport/stale version and rollback protection; actual rollback runs after test transaction rollback. No hosted credentials used.
- New frontend source and tests lint clean; automatic compilation clean. Isolated service bundle and production web build pass.
- Real browser: all four game selections, unavailable create/join gating, filters and refresh, desktop and 390px mobile, no overflow, Chatrooms return. Screenshots inspected. No signed-in match browser verification: Lovable auth-session explicitly refused this user-managed Supabase backend.

## Exact activation blockers

1. Separate review/approval and staging validation of Proposal 12 against the existing `profiles`, `social_friendships` and `auth.uid()` interfaces. No startup migrations or fallback in-memory rooms.
2. A long-running host for `services/multiplayer` with the existing Supabase connection and explicit Yaarzo origin allowlist. The stateless web application cannot own Socket.IO matches. Environment names and commands are in the service README; no secret values supplied or modified.
3. Public `VITE_YAARZO_MULTIPLAYER_URL` pointing at that authorized HTTPS service. No bearer is sent anywhere until this real service destination is configured.
4. Authorized registered-account acceptance for full matches, refresh, account switch, restart, multi-host delivery and hosted RLS/result checks. Local fake identities and local SQL do not prove hosted security.
5. Confirm rights to externally redistribute the pinned TurnUp engine source; no license file was found.

Across instances, persisted reads recover within the two-second loop; same-instance acknowledged updates publish immediately. No unverified latency target or unattended bot service is promised. Leaderboards rank wins, then fewer played matches, then stable UUID; in-game scores are not aggregated across incompatible games and no reward amount is invented.

## query7711 continuation

Completed work was preserved. Late create/resume/command completions and polling reads no longer restore a previous room subscription. Room changes reuse the connection; old-room events and acknowledgments cannot select an old target. The original retry UUID and expected version survive a missed acknowledgment and a newer live state. Broadcast recipients are reverified immediately before private state delivery. Disconnected boards and lobby actions are disabled. Positive bot requests are refused because no unattended bot scheduler is supplied.

Current checks: 339 application tests, 29 service tests, changed-source lint, automatic compilation, standalone service bundle and production web build passed. Actual desktop/mobile Games checks passed for four selections, unavailable action gating, overflow and friends-filter refresh, without browser errors. The first browser script used incorrect button names; it was corrected from source and rerun successfully. No SQL fixture or live SQL was run in this continuation; earlier local SQL results above are historical evidence, not hosted verification. All database proposals, including 10 and 11, remain untouched. Restart tests use an in-memory retained store fixture; real database/process/host recovery still needs activation and authorized accounts. No deployment, secrets, RLS or production configuration was changed.

## Cross-path recovery check

Rule: a late update must never pull you back into a previous room or account, and retrying an unacknowledged command must not perform it twice.

| Place read in this continuation | Current finding |
| --- | --- |
| Games create/join/invite/ready/start actions (`src/components/games/games-hub.tsx`) | Shared account/target-fenced transport; action and JOIN retries retain request identity. Public-room lists are cleared on account/target transitions. Creation has no deduplicated creation contract and is not promised idempotent; its response is target-fenced. |
| Four game action boards and live scoreboard (`game-board.tsx`, `games-hub.tsx`) | All use selected room state and shared commands; disconnected controls disabled. Finished boards emit no moves. |
| Room resume/refresh and events (`use-multiplayer.ts`, `recovery.ts`) | Same-account target changes keep connection; stale targets and versions rejected; identity cleanup disconnects old socket. |
| Runtime create/resume/receipt/command and two-second read loop (`services/multiplayer/src/runtime.ts`) | Selection revisions fence late subscription updates and polling errors; transport and identity checks apply. |
| Broadcast delivery (`runtime.ts`, `core.ts`) | Recipient session and transport rechecked; selected-room check repeated; recipient-only clone/redaction. |
| Persisted room/receipt/result paths (`store.ts`, review-only `12-yaarzo-multiplayer.sql`) | Room/actor/request receipt key, locked expected version and transport, immutable completed match guard; no settled rows altered by this continuation. Hosted behavior unverified. |
| Global/friends/game leaderboard and own history (`games.functions.ts`, `games.server.ts`, Proposal 12 leaderboard) | Caller-scoped read and auth-revision query keys; no room-selection side effects. |
| Games route and shell entry (`src/routes/games.tsx`, existing Games branch in `yaarzo-screen.tsx`) | Pass the URL target to the same Games hub; no alternate engine or independent transport. |

No separate game background jobs exist in the inspected runtime; its timer is the recovery path covered above. Existing finished matches, settings and permissions remain unchanged. Two additional corrections after the cross-path read: private-room JOIN retries now reuse their request UUID, and old public-room lists clear across account/target changes. Final full suite: 339 application tests; 29 service tests remain passing. Final production build and desktop/mobile browser checks passed.
