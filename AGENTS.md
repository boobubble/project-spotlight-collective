<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.

## What Lovable manages

Rules outside this block are the project's own. Change the pieces below in
Lovable, not by hand. With the [Lovable MCP](https://mcp.lovable.dev)
connected, `send_message` asks Lovable to do it; otherwise ask the user to
use the editor.

- **Database.** Do not add or edit `supabase/migrations/` or `drizzle/`.
  Ask Lovable to change the schema.
- **Generated files.** Do not edit a file whose header says it is automatically
  generated.
- **AI gateway.** Keep model calls on Lovable's gateway, and keep
  `LOVABLE_API_KEY` out of browser code.
- **Connectors.** Lovable provides native connectors. `list_connectors` shows
  which are enabled; `add_connector` only returns the dashboard link. When a
  connector is enabled, calls go through the connector gateway and need
  `LOVABLE_API_KEY`. When Lovable does not provide one, users can bring their
  own key and store it in Secrets.
- **Secrets.** Lovable manages them. Do not put secret values in the repo.
<!-- LOVABLE:END -->

- Restore the uploaded TanStack application in place, preserving target dependency versions and generated integration files; this keeps the connected environment intact.
- Attach the current session bearer through the application-owned function middleware in `src/lib/auth-attacher.ts`; authenticated server calls need verified session context without editing generated clients.
- Track restoration capabilities and current verification in the migration ledger and roadmap; historical source checkpoints are evidence to retest, not proof of current success.
- Recovery authorization comes only from a provider recovery event bound to the verified current user; user-controlled URL markers are not authorization.
- Reconcile every loaded history page and acknowledge persisted writes independently of enrichment; limited latest-page reads must not preserve stale content or mislabel successful sends.
- Never destructively clean draft uploads with a separate association check; cross-instance races require atomic infrastructure before byte deletion is enabled.
- Refresh chat collections after same-account operations without resetting identity or the selected conversation; only verified identity transitions clear private state.
- Translate signed attachment paths onto the browser-accessible configuration origin; the server request origin may be inaccessible from the browser.
- Scope administrative query caches and asynchronous mutation acknowledgments to the auth revision; a previous account's settings and audit history must not remain visible after an identity transition.

- Keep unapplied infrastructure proposals in db/proposals, never managed migration directories or startup code; protected infrastructure requires separate approval.
- Validate proposed social RPC responses at the server boundary and return serializable DTOs; generated database types stay untouched until approved regeneration.
- Derive platform administration from caller-scoped current_user_has_role before privileged reads; admin summaries never return private message bodies or credential-bearing rows.
- Fence asynchronous chat actions by auth revision, identity and selected target; late completions must not select a previous account's conversation.
- Keep draft image bytes and object URLs local and scope their upload queue to auth revision and selected target; only acknowledged uploads enter a message.
- Use optimistic record versions and actor-scoped retry keys for administrative catalogs; an old edit must never overwrite a newer acknowledged record.
- Validate infrastructure proposals only through a disposable Unix-socket database fixture; local SQL results do not establish hosted authorization or provider compatibility.
- Keep live-media adapters provider-independent and unavailable until a real authorized transport is supplied; never mint client rewards or simulated connections.
- Coins are out of scope: no coin action, currency, balance or reward exists in contracts, UI or proposals; XP is the only ledger currency.
- Keep social workflow helpers client-safe and sort/filter only explicitly labeled loaded-page results; pending service adapters remain the authority for persistence and access.
- Chat Broadcast and filtered INSERT/UPDATE CDC events are batched hints for V5-authorized cursor/ID reads; only an authorized read returning an observed ID reduces polling, because a subscribed socket does not prove hosted delivery.
- Keep the personal chat channel identity-scoped and receipts off the message receive loop; room switches must not reconnect the personal channel or block delivery on read acknowledgments.
- A text send acknowledges the authoritative V5 row without enrichment, and hot chat RPCs may omit display-name lookups; persistence and current access remain verified by existing V5 RPCs, never by profile caching or broadcast content.
- Publish only persisted message identifiers on an already joined private V5 topic after a current-target send acknowledgment; reduce fallback polling only when the authorized receiver read returns a hinted row, because client hints are not persistence or delivery proof.

- Apply platform presentation through shared semantic tokens, design-system controls and the social section heading; this keeps existing service and authorization behavior unchanged across all screens.

- Feed support widgets use existing caller-scoped social page functions and auth-revision query keys; unavailable data is never replaced with reference screenshot balances or activity.

- Competition levels, streaks, badges and missions are derived from server records (ledger XP, `social_competition_progress`); an absent contract renders locked states, never client-computed rewards.

- Competition finalization is the single NULL-to-user transition of `winner_id`; proposals record placements and XP from that event with deterministic ledger keys and enforce caps, entry types and settings locks in triggers for every writer, never by replacing `social_execute` — one model keeps the existing automatic results intact.

- A proposal rollback that drops stored history requires a stored maintenance lock set by its preserve step and a two-way archive comparison before any drop; a session-only lock or a one-way check lets writes between the two steps be lost.

- A proposal row trigger that forbids deleting stored rows gets a statement-level TRUNCATE twin and a test for both; a row trigger alone lets a privileged TRUNCATE remove them.

- Keep independently implemented four-game rules and Socket.IO under services/multiplayer; verify existing Supabase identities and persist authoritative state/results, because the stateless web runtime must not own matches or duplicate identity/XP.
- Expose the leaderboard through a SECURITY INVOKER wrapper with its caller-scoped calculation in the non-exposed private schema; this preserves cross-user statistics without publishing an elevated API function.

- Search through bounded V5 pages with continuation and auth/target/query fencing; admin queries bypass current access and blocks.
- Derive attachment kind from MIME; retain V5 upload limits because bucket settings cannot widen its send contract.
- Insert emoji at the scoped textarea selection within the message limit; prevent split emoji and cross-target edits.
