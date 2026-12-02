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

## Yaarzo (restored from the original project archive)
- Keep the `/admin` console isolated with UI-only demo states, except Admin → Chat Settings, so unverified admin actions never reach live services.
- Every `/admin` route declares `noindex, nofollow` and stays out of the sitemap; management screens must never be publicly discoverable.
- Chat limits and rules live only in `chat_settings` / `chat_rate_limit_settings`, changed through admin-checked `chat_admin_*` functions; never hardcode or enforce them in app code.
- Chat reads/writes go through server functions in `src/lib/chat/chat.functions.ts`, which derive the caller from a verified Supabase token or a hashed guest cookie and only then call the service-role `chat_*` functions; never accept user or guest IDs from the browser.
- Guests get no Realtime access and receive updates by server polling, because guests hold no token Realtime policies can verify.
- Treat private Realtime events as doorbells and fetch authorized data from the server; retain polling (2.5 s visible, 15 s hidden, backoff to 30 s) so hosted event loss never loses messages.
- Keep the shared chat screen under components, not exported from a route module, because route splitting can break sibling route imports.
- Never run a chat migration from the app side; schema changes are separate, reviewed single-transaction SQL.
- Keep one Auth identity listener in the root-mounted ChatAuthState provider; chat consumes its revision and recovery consumes its callback state to avoid competing subscriptions and refresh storms.
- Password recovery uses the public reset page, requires a recovery callback plus a verified Auth user, and omits current_password because recovery sessions use different password-change rules.
- Attachment bytes pass through verified server uploads to private Storage; message association remains in the V5 send RPC, retrieval checks chat_can_view_attachment before a short-lived signed URL, and cleanup only removes the current owner's unassociated uploads.

