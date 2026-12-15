# Yaarzo chat performance and feature sprint

Date: 2026-12-13. Request: request6410. Status: application improvements implemented; protected infrastructure dependencies remain unapplied. Nothing published.

## Delivered

| Work order | Current outcome |
| --- | --- |
| 1. Message delivery | Filtered INSERT and UPDATE Postgres Changes listeners wake the existing batched V5 read loop. No payload body/seq is trusted. Existing message/reaction Broadcast hints, post-ack hints, personal unread channel, typing and polling remain redundant. No DELETE subscription. |
| 2. Attachments | Private image storage already exists; MIME-based image/video/audio/document display added, with the same short-lived signed retrieval and lifecycle guards. Current uploads remain PNG/JPEG/WebP/GIF, four per message, 5,242,880 bytes each because V5 explicitly enforces this. Non-image upload/send is not enabled. |
| 3. Emoji | Existing design-system picker, curated emoji, caret insertion/selection replacement, focus restoration, target/identity reset, and the existing 2,000-character cap. Works for registered users and valid guests without dependencies. |
| 4. Message search | Search button opens an actual conversation search. Each 25-row page comes from unchanged, verified-identity `chat_list_messages`, preserving membership/guest/block rules. 320ms debounce, literal case-insensitive matching, removed-message exclusion, errors/retry, target/auth/query fencing, at most 500 scanned messages per call, and Search older messages until end of history. No admin query bypass, receive-cursor mutation or client-only permission check. |
| 5. Disappearing messages | Not enabled: room expiry column and secure read/setter/scheduling interfaces are absent. Room creation shows the unavailable option instead of claiming an active timer. Safer requirements and approval blockers are documented. |

## Current read-only hosted findings
- The `supabase_realtime` publication contains no tables. Adding a listener alone cannot make it deliver. The exact additive proposal is `db/proposals/09-chat-postgres-changes.sql`; **not executed or locally SQL-validated**.
- `chat_messages` SELECT RLS applies to authenticated callers, checks room readability/DM membership and filters blocked senders. Security-definer V5 authorization is not itself a Postgres Changes policy.
- `chat-attachments` exists, is private, allows exactly the four current image MIME types, and has a 5,242,880-byte bucket limit.
- `chat_rooms.disappearing_messages_seconds` is absent.

## Verification
- **185 tests passed across 34 files**. Existing suite preserved, mocks updated for the new search function; new coverage checks emoji caret/range/limit, literal matching, bounded pagination/continuation, later-page access denial, guest/signed-out boundaries, stale query/account completion, filtered CDC events and late target events.
- **Changed-source lint: zero errors and warnings** on the final run (see final verification output). No generated integration files, dependencies or lint rules changed.
- **Automatic preview build: OK**. No manual project build/typecheck run.
- **Real guest browser flow:** join, insert emoji in the middle of a message, send, wait for acknowledged persistence, reload and read back, search that persisted message, missing-query empty result, delete own test message through the existing UI, confirm deleted content is excluded from search, and end guest session. No runtime exceptions. The test message was soft-removed through V5; no existing user data was deleted.
- **Screenshots inspected:** 949×551 desktop/current viewport and 390×844 mobile search; no horizontal overflow. No blank or overlapping search controls. Existing signed-out chat remains intact.
- All content routes inspected for app-specific head metadata; existing content-route titles/descriptions/OG/card tags preserved. Admin layout has only noindex metadata and is not a standalone content page.

## Not verified / not done
1. Hosted authenticated CDC delivery and p50/p95: requires separate publication approval and two authorized registered-user sessions. No <500ms claim. Guests do not have JWT/RLS identity and still use polling; changing a registered-user listener cannot solve the stated cross-guest p95.
2. Non-image 50MB uploads: conflict with the required unchanged V5 attachment validation. A bucket setting or `kind` column cannot fix this; approve a secure versioned association/send interface or a reviewed implementation update first. The brief also disagrees on exact byte limit: 50,000,000 vs 52,428,800.
3. Room message expiry: requires approved setting permissions, expiry semantics and authorization on every history/ID/search/attachment read path, plus idle-room scheduling. The supplied hard-DELETE trigger risks reply history, incomplete expiry and public privileged execution; it was not used.
4. Real registered-user DM search and media playback: unit/lifecycle authorization tests pass, but authorized registered sessions and supported persisted non-image records were not supplied for live verification.
5. Local proposal SQL fixture validation is not performed for proposal 09. It stays review-only.

## Scope preserved
No V5 RPC contract, merge/sync history algorithm, social module, admin route, moderation behavior, Auth setting, role, grant, RLS policy, bucket, database schema, generated integration file, dependency or deployment was changed. Existing destructive draft cleanup remains disabled.

Details and secure follow-up requirements: `db/proposals/09-chat-sprint-review.md`.
