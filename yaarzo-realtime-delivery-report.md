# Yaarzo V5 real-time delivery continuation

Date: 2026-12-03. Scope: chat application only. Social/admin modules, generated integrations and protected services unchanged. Nothing published or deployed.

## Findings

- Lobby and active DM use private Supabase Broadcast topics `room:<id>` and `dm:<id>`. The identity-scoped `user:<id>` topic carries DM summary hints. Typing is ephemeral Broadcast. Guests use server-authorized polling; roster/presence uses the existing V5 heartbeat.
- Read-only hosted catalog inspection found the enabled `chat_messages_ring` AFTER INSERT/UPDATE trigger invoking `chat_ring_message`. The existing function sends private ID/sequence hints. Realtime SELECT authorizes readable topics with `chat_can_access_topic`; INSERT permits Broadcast when `chat_can_send_typing(topic)` succeeds. Despite its policy name, the current INSERT predicate does not restrict the event name to typing. No policies were changed.
- The `supabase_realtime` publication currently has no tables. There is no Postgres Changes subscription in the chat hook; adding one alone would not enable delivery. No publication changes were attempted.
- An established WebSocket is not proof that database-generated Broadcast is reaching clients. Historical tests did not observe message/reaction trigger delivery; its hosted root cause is not established by catalog inspection.

## Application improvements

- After the authoritative V5 send acknowledgment, an authenticated sender publishes an ID/sequence-only `message` hint through its already joined private channel. No body, attachment URL, profile, token or optimistic row is broadcast. The acknowledgment and sender rendering never await this hint.
- Only the current identity/target may publish. A late send completion after target/account switching cannot ring the new channel. Guests never publish. Disconnected channels do not intentionally invoke the SDK's HTTP fallback; transport errors remain independent of persistence.
- Receivers batch hints and read through the existing V5-authorized cursor/ID paths; payload content is never rendered or used as authorization. Database and client hints can overlap without duplicate rows. Existing cursor draining, retry keys, missed-message reconciliation and reconnect recovery remain.
- Fast polling is retained until an authorized read actually returns a hinted persisted row. A fabricated valid-looking ID cannot itself mark delivery healthy or slow the safety fallback.
- The existing 40 ms event batch remains. Healthy delivery retains 15-second safety polling and 60-second loaded-range reconciliation; this is deliberate recovery coverage, not a claim that all polling has been eliminated. Without observed authorized delivery, the visible fallback remains 2.5 seconds.

## Current verification

- Full test suite: **127 passing tests across 27 files**. Tests separately cover room/DM hint publication after acknowledgment, receiver reads before a polling interval, overlapping hints without duplicates, rejection of payload content, lost responses, target-switch fences, disconnect/reconnect, and invalid/unconfirmed delivery hints. These are local regressions with mocked transport, not hosted authenticated WebSocket tests.
- Changed chat/source/test lint: zero errors and warnings.
- Automatic preview build: build OK after application edits.
- Signed-out Chromium at 770 × 551: chat entry rendered, no horizontal overflow, no runtime errors, and no Supabase chat socket opened for a signed-out visitor. This does not verify authenticated delivery.
- All content-route metadata inspected and preserved. The reported `src/App.tsx` path is absent; no unrelated substitute file was added.

## Latency results and blockers

| Requested current authenticated metric | Lobby p50/p95 | DM p50/p95 |
|---|---|---|
| Optimistic display | Not measured | Not measured |
| Persistence acknowledgment | Not measured | Not measured |
| Receiver delivery | Not measured | Not measured |

The authorized session tool returned a refusal: this Supabase backend is user-managed and Lovable cannot mint its session tokens. Two independently authorized authenticated sessions are therefore unavailable here. No credentials were requested, no users/roles were created, and no Auth settings were changed. Under-50 ms display and under-500 ms receiver p95 are **not established**. New authenticated results must not be inferred from local timers or prior guest measurements.

Prior two-guest results remain historical, not a rerun: display p50/p95 86.8/115.2 ms; acknowledgment 668.2/701.4 ms; receiver 3867.8/4157.7 ms. Guests intentionally retain polling, so the new authenticated hint path does not change their delivery guarantee. Since post-ack hints include persistence round-trip time plus receiver read time, they alone cannot promise receiver p95 below 500 ms when acknowledgment already exceeds that budget.

Still required: real two-user authenticated Lobby and DM runs with WebSocket frame evidence, p50/p95 sample distributions, reconnect gaps, revoked-access checks and duplicate/loss counts; diagnosis of provider database Broadcast delivery if it remains absent. Infrastructure changes require separate approval. Existing trigger delivery remains the preferred pre-ack notification path; the client hint is a redundant post-ack wake-up, not a second chat system.