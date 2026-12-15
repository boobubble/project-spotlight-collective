# Proposal 11 review: guest Feed and Poetry read access

Read-only review by code and SQL inspection. No SQL was executed, nothing was applied, and the hosted
database was not contacted. "NOT VERIFIED" means it can only be confirmed on the hosted database or
in code that does not exist yet. Earlier local fixture results are not security proof for hosting.

## 1. Guest session validation

| Check | Result | Evidence |
| --- | --- | --- |
| Client cannot pass an arbitrary guest UUID | PASS by design, NOT VERIFIED live | `db/proposals/11-guest-social-read.sql`: `REVOKE ALL ... FROM PUBLIC, anon, authenticated`, `GRANT EXECUTE ... TO service_role`, plus a post-check that aborts if a client role can execute. No server function calls it yet, so the "id only from the cookie" rule is still to be written. |
| Server resolves cookie to a session | PASS (existing code) | `src/lib/chat/chat.server.ts` `resolveActor()`: reads httpOnly cookie `yz_guest`, requires 64 hex chars, hashes it (`sha256Hex`) and calls `chat_resolve_guest_session` with the service client. The guest id comes only from that result. Cookie is set httpOnly/secure in `guestJoin` (`src/lib/chat/chat.functions.ts`). |
| Revoked and expired sessions rejected | PASS in both layers, NOT VERIFIED live | V5 `chat_resolve_guest_session`: `revoked_at IS NULL AND expires_at > now()`. Proposal 11 repeats the same test on `chat_guest_sessions`. The local fixture used stand-in tables, not the hosted ones. |
| `guest_access_enabled` respected | FAIL (edge case) | `NOT (SELECT guest_access_enabled ...)` evaluates to NULL when `chat_settings` has no row, and the read is then allowed. V5 seeds the row, so this is unlikely, but the check must fail closed. Fixed in revision 2 (`IS NOT TRUE`). Note `chat_resolve_guest_session` itself does not test this switch, so the function's own check is the only one. |
| Banned guests refused | FAIL | Registered readers are stopped by `social_caller_banned()`. Proposal 11 has no equivalent, and `chat_resolve_guest_session` does not check bans, so a guest under a site-wide ban keeps reading. Fixed in revision 2. |

## 2. Comment and content privacy

| Check | Result | Evidence |
| --- | --- | --- |
| Only comments of the requested entry | PASS | Comment query filters `entry_id = _entry_id AND kind = 'comment'`; it runs only after the entry is confirmed `kind` post/poem, `status = 'published'`, `parent_id IS NULL`, `community_id IS NULL`, else `detail_unavailable`. Likes, bookmarks, reports, votes and member rows are never returned. |
| Deleted or hidden comments | PASS (nothing to filter) | `social_interactions` has no deleted, hidden or status column (id, entry_id, user_id, kind, body, author_name, parent_id, competition_id, created_at). A removed comment is a removed row. If soft-delete is added later, this function must be updated. |
| Restricted content | PASS for entries, gap noted | Drafts, pending, closed, community, confession and competition entries are excluded. Comments or posts written by a now-banned member are still shown, exactly as registered users see them today; reports do not hide content anywhere. Parity, not a new leak. |
| Author information | PASS with note | Returns `authorId` (account id) and the stored `authorName` only. No email, username, bio, avatar, gender, XP or friendship; `profiles` is `[]`. The account id is already visible to guests in the chatroom member list. It could be blanked for entries, but the comment shape requires it. |
| Missing visibility filters | 2 found | Guest ban and fail-open settings check (above). Also a search ending in `\` raises a pattern error (also true of the live member search); fixed in revision 2. |

## 3. Frontend integration and pagination

| Check | Result | Evidence |
| --- | --- | --- |
| Frontend calls it through the server | NOT IMPLEMENTED | `getSocialPage` (`src/lib/social/social.functions.ts`) requires a signed-in account and calls `social_page`. Nothing calls `social_guest_page`. `CommunityWorkspace` (`src/components/social/workspace.tsx`) shows the "Join Yaarzo / Login" prompt when there is no account. |
| Response fits Feed and Poetry components | PASS for shape, NOT VERIFIED rendered | A hand-built response with exactly the proposal's keys parses through `pageSchema` in `src/lib/social/contracts.ts`. Real database output and on-screen rendering were not exercised. |
| Pagination | PASS by inspection | 30 per page with a 31st-row `hasMore`, same as `social_page`; the UI's "More" button reads `data.hasMore`. |
| Search | PASS by inspection | Title, body and category, same rule as `social_page`. The period and "mine" filters are not supported for guests and must be hidden. |
| Detail loading | PASS by inspection | `_entry_id` returns the single entry plus paged comments, matching the detail query in `workspace.tsx`. The detail view contains like, comment, reply, bookmark and report controls that need a read-only mode. |
| Registered users unchanged | PASS by inspection, NOT VERIFIED live | The proposal adds one function and alters no table, policy, grant or existing function; no app code changed. |

## Corrections (revision 2)

`db/proposals/11-guest-social-read.rev2.sql` — original file left untouched. Same signature and grants,
so `rollback/11-guest-social-read.rollback.sql` is unchanged. Revision 2 has not been run anywhere.

1. `guest_access_enabled ... IS NOT TRUE` (fail closed).
2. Refuse guests with an active site-wide ban in `chat_restrictions` (`restricted`).
3. Strip `\` from the search text.

## Remaining work (after approval)

1. Run revision 2 on the local disposable fixture, adding cases for a banned guest, a missing
   settings row and a `\` search.
2. Apply revision 2 to hosting (separate approval), then confirm on hosting that anon and
   authenticated calls are refused.
3. Server: a guest page function that takes section, search, page and entry only, gets the guest id
   from `resolveActor()`, calls `social_guest_page` with the service client, validates with
   `pageSchema`, sends `Cache-Control: private, no-store`, and maps errors to plain messages.
4. Screens: read-only Feed and Poetry for guests (no composer, like, comment, bookmark, report,
   filters), keeping the Join Yaarzo / Login message on restricted actions; query keys scoped to the
   guest identity.
5. Tests, then a browser check as a guest and as a registered user.
