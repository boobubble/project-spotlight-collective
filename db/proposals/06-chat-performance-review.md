# Chat V5 performance — approval-only infrastructure review

Status: proposal only. No SQL, schema, indexes, RLS, triggers, grants, Auth, Storage, secrets or deployment were changed or executed for this task.

## Evidence and priorities

1. **Hosted message/reaction doorbells:** historical joined-channel checks did not observe database broadcasts. The current client now accepts both direct and wrapped provider envelopes. A subscribed socket alone is still not delivery evidence. Obtain an authorized two-user session and measure room and DM trigger delivery before changing infrastructure. Inspect topic authorization, trigger delivery and provider logs; never make channels public or permit client-published message bodies as authoritative.
2. **Index review:** inspect existing definitions and query plans first. Candidate paths are room + seq and conversation + seq cursor reads; conversation membership by user/conversation; read pointers by user/target; attachments and reactions by message ID; blockers by blocker/blocked ID; active restrictions by actor/room. These are candidates, not statements that indexes are absent. Add only indexes shown to improve actual plans; avoid redundant indexes and preserve V5 invariants.
3. **DM unread summaries:** `listChatConversations` still performs one exact count per visible DM. A separately reviewed caller-scoped aggregate RPC could return summaries and unread counts in one query. Preserve hidden membership, blocks, deleted-message handling, caller verification, grants and RLS. Do not replace exact counts with capped client-side approximations.
4. **Presence:** the verified system uses V5 heartbeat/list-presence every 25 seconds with a 60-second online window; guests intentionally have no WebSocket channels. Supabase Presence cannot safely replace this until the actual private-channel Presence policies and provider behavior are verified. Never accept client Presence profiles as authorization or enable public presence as a shortcut. No policy changes were attempted.
5. **Missed edits/reactions:** without an approved durable change cursor, periodic reconciliation of the complete loaded range remains necessary. A versioned change feed or change cursor could remove this cost after its authorization, retention, ordering and reconnect semantics are reviewed. Do not use insert `seq` to infer updates.

## Approval and verification gates

- This document authorizes nothing and contains no runnable migration.
- Any infrastructure change needs separate explicit approval and disposable-fixture tests first.
- Measure authenticated lobby/DM p95 delivery, unauthorized subscriptions, revoked access, edits/reactions, account switching, multiple tabs and reconnect gaps using real authorized sessions after approval.
- Preserve current safe polling until hosted persisted-message broadcasts are measured successfully.