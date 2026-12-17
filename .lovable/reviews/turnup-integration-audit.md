# TurnUp → Yaarzo integration audit

## Current status — query4048

The owner authorized Proposal 12, which is now applied with a private-wrapper security correction. The live security scan has no remaining multiplayer finding. TurnUp metadata has no declared license and the pinned tree has no license/notice file; all copied engines, helpers, RNG/palette and board data were removed from active source and replaced with independently written Yaarzo implementations. 339 app tests, 46 engine/socket/health tests, 17 local SQL assertions, live read-only API access checks, strict service checks and production bundles pass. Hosting configurations are prepared, not deployed. Remaining dependencies are a connected long-running HTTPS host, its real public origin, and actual authorized registered sessions.

The original comparison below is historical audit evidence, not a claim that the original engines remain in Yaarzo. Current details and exact file changes are in `yaarzo-multiplayer-report.md`.

## Historical source comparison

Source pinned to Sufyan-Farooq/TurnUp.io @ 2ab644919b64c6f2a24e32366b79f4dc34708576. Four engines are present. Original source was inspected under /tmp/turnup-audit; source-specific paths below refer to that pinned checkout.

| Area | Original finding | Yaarzo correction |
| --- | --- | --- |
| Identity | Separate source authentication/user persistence | Existing Supabase getUser + profiles.id only; services/multiplayer/src/server.ts |
| Private rooms | server/src/server.ts:812–950 admitted by code alone | Targeted, expiring, hashed, one-use host invitations; core.ts, runtime.ts |
| Superseded sockets | server/src/server.ts:1088 had no current transport fence | Persisted latest transport plus locked atomic commit check; proposal 12 |
| Action replay/concurrency | No actor retry receipt / expected version | Room+actor+request uniqueness and expected version; runtime.ts/store.ts/proposal 12 |
| Restart/multiple instances | In-memory rooms at server.ts:84–87 | Persisted snapshots loaded per command; two-second read recovery across instances |
| UNO secrecy | Other hands hidden but RNG still exposed | Receiver-specific cards, hidden deck, stripped RNG; core.view |
| Results | Non-atomic saveMatchOutcome at server.ts:445–543; fresh result IDs | Stable match UUID, one transaction for final state/results/receipt; proposal 12 |
| Placement | Every non-winner rank 2, ludo hardcoded 57 | Engine finish order, reverse Monopoly elimination order, progress standings and six-player geometry |
| Client winner | GameOverScreen fabricated first player without winner | Only authoritative winnerId; missing winner is draw, never fabricated winner |
| Leaderboards | Per-game wins only; no global/friends/own rank | Server aggregation: global/friends/game, own rank, bounded pagination; no invented point/XP rewards |

Verification: 28 Bun engine/real-socket regressions across four games; 333 Vitest app regressions; disposable SQL fixture with 14 explicit checks plus transport/version rejection blocks, atomic finalization, own-history RLS and actual empty rollback. Real socket tests use an injected fake identity and store, not hosted Supabase authentication or hosted SQL. SQL fixture proves local contracts only. Browser checked signed-out Games cards, URL filters, refresh, disabled unavailable actions, mobile overflow and Chatrooms navigation. No hosted play or security completion is claimed.

Historical blockers above are superseded by the current-status section. Proposal 12 is applied; restricted source was replaced. Hosting and real authorized registered-session acceptance remain external. Proposals 08, 10 and 11 are untouched.
