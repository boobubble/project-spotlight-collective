# TurnUp → Yaarzo integration audit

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

Remaining external requirements: separately reviewed persistence activation; long-running authorized service host + exact allowed origins + web service URL; real authorized registered sessions for full hosted game acceptance. No license file was found in the pinned checkout; confirm rights before external redistribution. Existing Proposals 08, 10 and 11 are untouched.
