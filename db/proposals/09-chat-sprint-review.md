# Chat sprint: protected infrastructure review

Status: approval-only; no hosted writes, SQL execution or deployment performed.

## Read-only hosted evidence, 2026-12-13
- `supabase_realtime` has no published tables.
- `chat_messages` SELECT applies to authenticated callers and checks readable rooms / conversation membership plus blocked senders. RPC permission is not a substitute for this RLS policy.
- The private `chat-attachments` bucket already exists: 5,242,880 bytes, PNG/JPEG/WebP/GIF. Do not recreate it.
- `chat_rooms.disappearing_messages_seconds` is absent.

## 1. Postgres Changes
`09-chat-postgres-changes.sql` is an additive, idempotent review-only publication change. It is not executed or locally SQL-validated in this sprint. Existing V5 broadcasts, reaction hints and post-ack client hints remain redundant until CDC delivery is actually verified. INSERT/UPDATE are filtered to one room/DM; no DELETE subscriptions. Payload content and seq never enter message state. Only an authorized V5 read of an observed ID slows fallback polling. Socket subscription alone is not evidence.

Stage with two real authenticated users and a third unrelated user; verify membership, private rooms, DMs, blocks, revocation, edit/deletion tombstones, disconnect/reconnect, repeated events and personal channel continuity. Record actual p50/p95. Guests cannot subscribe to caller-RLS CDC: their identity is an HttpOnly cookie, not a Supabase JWT. Their 2.5s polling fallback remains unchanged; this change cannot promise the requested cross-guest <500ms.

## 2. Broader attachments
The existing V5 `chat_send_message` verifies Storage metadata, an image-only path regex and a 5MiB maximum. The requested 50MB videos/audio/documents cannot be enabled by changing the bucket or UI alone. This conflicts with the instruction not to alter V5 contracts. Keep current upload validation and signature verification. Type-aware rendering now derives kind from MIME; no kind column/type regeneration needed.

Before implementation, separately approve an additive, versioned attachment-send/association interface or an explicitly reviewed V5 implementation update. It must authorize verified current sender/target, serialize idempotency and association, validate actual bytes and normalized extension/MIME mappings, and use trusted stored metadata rather than client kind/size. Decide one byte limit (the brief disagrees: 50,000,000 vs 52,428,800), global/request upload limits and browser compatibility (HEIC/MKV are not universally playable). Check ZIP/RAR contents and scanning requirements. Add private bucket settings via the Storage API, not SQL INSERT into managed storage tables. Review all existing permissive policies. Preserve signed retrieval via `chat_can_view_attachment`; no public bucket, no unrestricted owner-prefix reads, no check-then-delete draft-byte cleanup.

## 3. Emoji
Implemented with existing design-system Popover/Button; no new dependencies. Insert at caret, replace selection, restore focus, respect 2,000-character cap, clear open picker at identity/target changes. Available to both registered users and valid guests.

## 4. Search
No admin-table search bypass. Each 25-row page comes from unchanged `chat_list_messages` with verified user/guest identity. Search scans at most 20 pages (500 messages) per request, case-insensitive literal matching, excludes deleted bodies, returns a continuation and supports Search older messages until end of history. Does not mutate active receive cursor/history. Debounced 320ms; results fenced by auth revision, target and query. Search does not use a `%...%` admin query or trust a supplied user ID. A later V5 denial fails the whole request instead of returning partial rows. Not a database-indexed full-text search: large histories require repeated bounded scans. Existing V5 rate/access rules stay authoritative.

## 5. Disappearing messages
Not enabled: no column, permission-checked setter or expiry read contract exists. UI shows an unavailable control rather than a timer that does nothing. The supplied trigger is unsafe: unqualified `created_at` can resolve to the room, cleanup only on sends leaves idle rooms untouched, hard DELETE can break reply references / reconciliation, and SECURITY DEFINER functions default to PUBLIC execution unless revoked. Do not execute it.

A separately reviewed implementation should:
1. Use nullable TTL with trigger-validated allowed values 3,600 / 86,400 / 604,800 / 2,592,000 seconds; no DM TTL.
2. Authorize a new caller-scoped room TTL setter (owner/admin policy explicitly approved), lock room settings, audit changes and decide whether settings apply retrospectively or snapshot TTL at send.
3. Store an immutable expiry timestamp per message; authorize expiry/tombstone projection in all current history, ID, attachment, reply and search read paths, including guests. Hiding only in React is not access control. The unchanged V5 contract constraint must be reconciled before this can ship.
4. Soft-remove expired content with the existing tombstone model (body null, `deleted_at` set), never hard-delete message IDs or attachment bytes. Use an authorized service-only scheduled batch with fixed search_path, explicit REVOKE PUBLIC/anon/authenticated and GRANT service_role. No per-send unbounded DELETE.
5. Ensure idle-room expiration, TTL boundary tests, target permission tests, cross-instance concurrency and replay tests, restoration/rollback preserving history, and private attachment access after expiry. Signed URLs issued before expiry remain valid up to their existing short lifetime; decide acceptable revocation guarantees.

No migration for steps 2/5 is drafted as executable SQL because their interface/security decisions conflict with the current no-V5-contract-changes requirement. No admin routes, moderation logic, social modules, Auth, policies, generated integration files or dependency versions changed.
