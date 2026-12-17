# Yaarzo multiplayer service

The isolated Socket.IO service reuses existing Supabase account UUIDs and profile names. The web app remains stateless; it never owns matches, creates accounts, grants XP, or introduces wallets.

## Current activation state

Proposal 12 and its security correction were authorized and applied to the existing Yaarzo Supabase project on 2026-12-17. All four game tables have RLS, snapshots/receipts/transports are server-only, and players can read only their own match history. The public leaderboard is a SECURITY INVOKER wrapper; its elevated, caller-scoped calculation is in the non-exposed `private` schema. Live API checks confirm the private schema is not exposed, anonymous reads/RPC calls are refused, and service reads succeed.

Hosting is **not deployed**: no long-running hosting account is connected. `VITE_YAARZO_MULTIPLAYER_URL` intentionally remains unset until a real authorized HTTPS destination exists. Never point it at a fake/demo host or send account bearers to an unapproved destination.

## Hosting configuration

The root-context `Dockerfile` builds and type-checks the service, packages it without credentials, runs as the `bun` user, and checks `/health`. `deploy/render.yaml` is an optional Render blueprint with unsupplied secret fields; `deploy/compose.yaml` binds to loopback for a host-managed TLS reverse proxy. Neither file deploys automatically. Container image tags and official blueprint field names were checked. The exact container filesystem/dependency layout was installed, strictly type-checked and bundled independently under a temporary folder; an actual image build was not possible because Docker is not installed here.

Supply these on the authorized host only:

- `SUPABASE_URL`: existing Yaarzo Supabase project origin.
- `SUPABASE_SERVICE_ROLE_KEY`: existing private service key; never in source or a `VITE_` variable.
- `YAARZO_ALLOWED_ORIGINS`: comma-separated exact approved Yaarzo origins, without wildcards. Current published origin is `https://project-spotlight-collective.lovable.app`; the current preview is `https://id-preview--5be5be72-ede6-4f40-b0fb-ce227e51b900.lovable.app`. Include preview only if that audience is approved.
- `PORT`: host-assigned HTTP port, default 3001. Terminate HTTPS on the host.

After the host supplies its real HTTPS origin, set public `VITE_YAARZO_MULTIPLAYER_URL` in the web app configuration and publish the web update. Do not copy private credentials into the image or a repository environment file. Any host payment/subscription is the account owner's action; none was purchased here.

## Commands and checks

From `services/multiplayer`: `bun install --frozen-lockfile`, `bun run typecheck`, `bun test`, `bun run build`, `bun run start`.

From the project root:

- `bun run test --maxWorkers=2` and `bun run build` for the web app.
- `nix shell nixpkgs#postgresql -c bash db/validation/multiplayer.sh` for a disposable Unix-socket-only fixture. It applies both SQL files locally, checks atomic persistence/security/leaderboards, and exercises the empty-only rollback. It never uses hosted credentials.
- `bun services/multiplayer/scripts/verify-live-read.ts` for read-only live provider checks using the already configured environment. It creates no accounts, sessions, matches, or results.
- `docker build -f services/multiplayer/Dockerfile .` on a Docker-capable host.

Current evidence: 339 app tests, 46 engine/socket/health tests, 17 local SQL assertions plus rejection/rollback checks, strict service type-check and both production bundles. All four engines complete legal simulated matches. Real sockets test synchronization, replay, supersession and recovery across instances and a restart with a retained store fixture. Running-service smoke checks confirm health, invalid bearer refusal and unapproved-origin refusal. Signed-out browser checks cover 1280×1800, 770×551 and 390×844.

## Security and consistency

- Every connect and command verifies the bearer with Supabase `getUser`; payloads do not choose player identity.
- The latest connection owns a persisted transport; final commits lock and verify it together with the room version.
- Room/actor/request receipts prevent action replay. Receipts return currently authorized state. Create-room requests do not have a deduplicated creation contract.
- Private friend invitations are targeted, hashed, expiring and single-use. Private snapshots never reach browser roles.
- Dice/shuffles use a secret 256-bit starting state; recipient views remove RNG and private decks/hands.
- Final state, result rows and acknowledgment receipts commit atomically. Finished rooms are immutable. Statistics are not XP.
- Same-instance updates publish immediately; authorized two-second re-reads recover cross-instance changes. No shared-event-bus latency claim is made.
- Production does not schedule bots. Legal-action helpers are test-only and never fabricate connections/results.
- `/health` returns only non-private service status; unknown HTTP paths are refused. Shutdown closes sockets on SIGTERM/SIGINT.

## Independent source and remaining verification

The pinned TurnUp repository declares no license in its GitHub metadata and contains no license/notice file. Its copied engines, bot helpers, palette/RNG implementation and board data were removed from the active source. `engine/independent.ts`, `engine/interfaces.ts` and `src/lib/games/monopoly-board.ts` are independently written Yaarzo implementations using public game mechanics and the app-owned action contracts. No restricted engine code is packaged for deployment.

Real registered-account acceptance remains unavailable here: this user-managed Supabase backend does not allow Lovable to mint its sessions. After authorized hosting, verify all four hosted matches, private invites, completion, persisted history/global/friends/game leaderboards, refresh, account transitions, process restart and concurrent hosts with actual authorized accounts. Local fixtures and anonymous live checks do not prove those signed-in hosted outcomes.

32 unrelated pre-existing security findings remain (7 no-policy notices, 24 elevated callable-function warnings, 1 leaked-password-protection warning). The multiplayer additions introduce no remaining linter finding. Proposals 08, 10 and 11, storage policies and unrelated configuration remain unchanged.
