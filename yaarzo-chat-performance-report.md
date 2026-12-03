# Yaarzo Chat V5 performance report

Date: 2026-12-03. Application-side changes only; nothing published or deployed.

## Architecture discovered

- The existing TanStack chat hook calls authenticated/guest-aware server functions, which derive the caller and use existing V5 PostgreSQL RPCs. The database remains the authority for persistence, current membership, moderation, mute/ban, blocks and retry keys.
- Initial history is 50 messages, with `seq` cursors for older/newer pages. Private room/DM Broadcast channels carry identifiers only; a separate private user channel carries DM unread hints. Guests do not subscribe.
- Before this task, visible polling ran every 2.5 seconds, hidden polling every 15 seconds, with a complete loaded-range reconciliation every fourth tick. Each successful message poll also awaited read marking and receipt fetching. Every message/reaction broadcast and send acknowledgment requested a full reconciliation. The personal channel was recreated on room/DM switches.
- Presence uses the existing V5 heartbeat and authorized roster every 25 seconds. Typing already uses throttled private Broadcast with five-second expiry.

## Changes implemented

- Preserved immediate optimistic sending, failed-send retry and server-owned idempotency; concurrent retries with the same actor/target/key are now coalesced. The composer consumes its draft synchronously to prevent a repeated submit from sending the same draft twice and respects IME composition.
- Text sends acknowledge the authoritative persisted row immediately without attachment/reaction enrichment queries. Hot message/roster paths avoid an unnecessary display-name query; identity/profile screens still load names. Authentication and V5 permission checks remain in place.
- Attachment/reaction enrichment runs concurrently for history reads; ordinary text pages do not query attachment metadata. Reaction lookup failures no longer silently overwrite existing reactions with an empty authoritative result.
- Broadcast hints are validated in direct or provider-wrapped form and batched for 40 ms. Inserts trigger authorized forward catch-up; edits/reactions trigger bounded target-scoped ID reads rather than complete history refreshes. The ID reader first verifies existing V5 access, fails closed on block-list errors and filters blocked senders.
- Forward catch-up drains all available 50-row pages immediately. Cursors never advance from send acknowledgments or Broadcast hints, so they cannot skip intervening messages from other senders. A failed read restores the cursor and pending update hints.
- Full loaded-range reconciliation remains for initial load, reconnect/focus, explicit moderation/block refreshes and every 60 seconds to recover missed edits/reactions. It still reconciles older loaded pages, not just the latest page.
- The fallback slows to 15 seconds only after an observed valid message event, not merely `SUBSCRIBED`; after 60 seconds without such evidence it returns to the proven visible 2.5-second fallback. Error backoff is capped at 30 seconds. Online/focus events wake recovery.
- Receipt fetching/read marking are detached from the receive loop and run at a 10-second visible cadence, with an initial 200 ms coalesced pass; unchanged read pointers are not written. They do not block display or run for guests.
- One personal channel follows verified identity independently of the active room/DM channel. Switching targets releases only the previous active channel. Event bursts are coalesced; summary/heartbeat requests do not overlap. Every tab still has its own isolated channels; cross-tab leader election was not introduced.
- Merge lookup uses a sender-scoped retry map rather than scanning the entire list for each incoming row, returns the same list after empty cursor reads and preserves ordering/duplicate prevention. Message rows are memoized and reply lookup is indexed.
- Lost send responses cannot downgrade a message already proved persisted by polling. Late acknowledgments remain fenced by identity/auth revision/target. Older-page requests have a synchronous in-flight guard; scroll anchoring and near-bottom scrolling remain intact.
- Social/admin screens, generated integrations and protected infrastructure are unchanged.

## Measured results — actual, not targets

### Real two-visitor lobby test

Environment: current local preview at localhost, headless Chromium, two isolated real guest cookie sessions, no network throttling, hosted V5 persistence, 10 alternating sends. Guests intentionally use polling rather than WebSockets. Final run was after application optimizations.

| Metric | Median | p95 |
|---|---:|---:|
| Click to optimistic DOM insertion | 86.8 ms | 115.2 ms |
| Click to observed saved acknowledgment | 668.2 ms | 701.4 ms |
| Click to observed message on other guest | 3,867.8 ms | 4,157.7 ms |

Optimistic time comes from an in-page mutation observer. Acknowledgment/delivery are observed wall-clock measurements including browser automation wait overhead, not database-only or provider timestamps. With only ten samples, p95 is the highest observation. Results are not a production SLA or an authenticated WebSocket benchmark.

**Neither the under-50 ms display target nor the under-500 ms delivery target was established in this environment.** Rendering/context fan-out, hosted request latency and guest polling remain bottlenecks. The real run verified no duplicates at either visitor, saved history after reload, a newly sent message recovered after the receiver went offline/online, and zero runtime errors. Guest sessions were ended; harmless performance messages remain in the test lobby history, with no destructive SQL cleanup.

### Large-history merge comparison

Environment: Bun in the same sandbox; previous committed implementation versus current implementation; 10,000 loaded messages plus 50 overlapping rows; five warmups and 30 measured iterations.

| Implementation | Median | p95 |
|---|---:|---:|
| Before | 7.47 ms | 8.65 ms |
| After | 1.83 ms | 3.29 ms |

This is a pure merge benchmark, not full UI rendering. Empty cursor reads preserve list identity. The local hook test also measured ten reaction hints collapsing into one targeted update call plus one forward read, with no loaded-history reread; a verified event keeps the next message poll at 15 seconds while receipts run independently. These are mocked request-count checks, not hosted WebSocket observations.

## Verification

- **118 tests pass across 26 files**, including new batch/cursor, wrapped-event, target authorization, no-enrichment text acknowledgment, repeated retry, lost response, target-switch and channel lifecycle regressions.
- Changed chat/source/test lint: **zero errors and zero warnings**.
- Automatic preview build/typecheck: **build OK**; manual builds/typechecks were not run.
- Real guest entry, lobby sending/receiving, persistence after reload, duplicate checks, missed-message recovery and sign-out were exercised through the UI. The original chat screen also rendered at the supplied 770 × 559 viewport with no runtime errors.
- Existing content-route titles/descriptions/social metadata were inspected and preserved.
- The reported `src/pages/NotFound.tsx` is absent in this TanStack project; no substitute file or fabricated fix was added.

## Remaining limitations and approval-only work

- The current backend is user-managed and the session tool cannot mint an authorized registered-user session. **Authenticated lobby/DM two-user delivery, hosted message/reaction broadcasts, registered-user typing/Presence, multi-user simultaneous sending, real unauthorized room/DM subscriptions, account switching and multi-tab behavior were not newly verified end-to-end.** Unit tests cover key fences/lifecycle/authorization paths, not hosted provider behavior.
- Existing historical hosted doorbell checks remain evidence to retest, not current proof. Wrapped payload support may address a provider envelope mismatch; this was not claimed as a confirmed hosted fix. The safe fallback remains enabled.
- Supabase Presence was not enabled without verifying the existing private Presence policies; the V5 roster remains authoritative. Typing remains transient Broadcast, not a database write.
- Exact unread counts still cost one count query per DM. The full loaded-range reconciliation still costs one request per 50 loaded rows on recovery/periodic reconciliation. UI context subscribers still incur some fan-out.
- No schema/index/RLS/function/trigger/grant/Storage/Auth/secret/environment changes or SQL were executed. No previous proposals were applied.
- Approval-only review is in `db/proposals/06-chat-performance-review.md`: hosted doorbell investigation, evidence-based index review, a caller-scoped unread aggregation RPC, authorized Presence verification and a durable update cursor. It is not an applied migration.