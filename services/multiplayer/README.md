# Yaarzo multiplayer service

This isolated Node/Bun Socket.IO service is not deployed by Yaarzo's stateless web application. It uses the existing Supabase account UUID and profile display name; it never creates accounts, XP or wallets.

## Activation prerequisites (not performed)

1. Review and separately approve `db/proposals/12-yaarzo-multiplayer.sql`. Confirm the existing `profiles`, `social_friendships` and `auth.uid()` contracts on staging. Apply through the approved database process, never startup.
2. Host this service on a long-running Node/Bun host supporting Socket.IO. Configure `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` for the existing Yaarzo project on that host; no values are included here. `YAARZO_ALLOWED_ORIGINS` is a comma-separated exact allowlist of the Yaarzo origins. `PORT` defaults to 3001. Do not allow arbitrary origins.
3. Set the web application's public `VITE_YAARZO_MULTIPLAYER_URL` to the HTTPS service origin. This is a non-secret service URL, not a new identity system. Never use a `VITE_` name for a service-role key.
4. Run real two-account acceptance on staging: private invite, all four games, completion, game/global/friends rankings, refresh, process restart and concurrent service instances.

## Commands

`bun install`, `bun test`, `bun run build`, `bun run start` from this directory. The root web application installs the Socket.IO client used by transport tests. Run `nix shell nixpkgs#postgresql -c bash db/validation/multiplayer.sh` from the repository root for the disposable SQL fixture. This starts a Unix-socket-only temporary database and never uses hosted credentials.

## Security and consistency

- Every connection and command revalidates the Supabase bearer with `getUser`. The player ID is never taken from action payloads.
- The most recent connection owns a persisted transport token. Final commit locks and validates that token in the same transaction as the room, closing cross-instance supersession races.
- Each action has a UUID retry key scoped to room and actor. Expected versions prevent concurrent stale edits. A receipt retry returns current authorized state without replaying the engine action.
- Private admission needs a targeted, SHA-256-hashed, expiring, one-use invitation. Only a host can invite an accepted Yaarzo friend. Invitation state stays in service-only snapshots.
- Recipient views remove RNG; UNO additionally hides opponent cards and deck contents. The browser receives no authoritative snapshot or result-writing capability.
- State/results/receipt are committed atomically. Results are unique by match and user, never XP. A completed room is immutable.
- Peer delivery is immediate within one instance; authorized persisted reads every two seconds recover updates across instances and process restarts. This intentionally does not claim sub-second delivery across multiple instances without a shared event bus.
- Human multiplayer is supported; the UI starts with zero bots. Imported bot helpers are used in engine regressions, not advertised as an unattended hosted bot scheduler.
- No scheduled jobs, deployment, production secrets, storage policies or existing social/chat RPCs are changed.

## Source

Engine code adapted from `Sufyan-Farooq/TurnUp.io` at `2ab644919b64c6f2a24e32366b79f4dc34708576`. Its separate JWT/accounts, Prisma persistence, ranking assumptions and unprotected private-room admission were not imported. The pinned checkout did not supply a license file; distribution rights must be confirmed before redistributing the imported engine source externally.
