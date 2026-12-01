# Yaarzo Native Chat — Audit, Architecture and Migration Plan

Status: **audit done, nothing applied to any database.** Waiting for your approval and your Supabase choice.

## 1. Audit — what exists today
| Area | Finding |
| --- | --- |
| Framework | TanStack Start v1 (React 19, Vite, Tailwind v4, shadcn/Radix), server functions on Cloudflare Workers |
| Chat UI | `src/routes/index.tsx` (`YaarzoChat`): left nav, chat window, Members panel, Profile panel, 4 themes + light/dark. `/chatroom` reuses it. Composer and member list are disabled ("Messaging unavailable") |
| Auth / profiles | **None in the app.** No sign-in, no profile table, no user IDs yet |
| Guest flow | Sidebar shows "Guest" with a disabled "Guest login unavailable" button |
| DMs / rooms list | Navigation items only ("Direct Messages", "Chatrooms"); no screens behind them |
| Admin | `/admin/*` UI-only demo console, noindex, isolated — untouched |
| CodyChat leftovers | **None in code.** Empty `src/routes/api/chat` folder removed. Mentions remain only in `README.md`/`roadmap.md` history. Secret `YAARZO_SESSION_ENCRYPTION_KEY` is now unused |
| Backend | ⚠️ **Lovable Cloud was enabled from your first message ("add supabase"), before your brief arrived.** It is empty: no tables, no functions, no storage, no data |

**Reuse:** the whole Yaarzo shell, panels, themes, mobile drawers. **Replace:** disabled composer, empty Members panel, placeholder guest button. **Missing:** sign-in, profiles, rooms, messages, DMs, presence, moderation.

## 2. Supabase choice — conflict to resolve
Your brief says "use only our own Supabase, not Lovable's". The project now has Lovable Cloud (itself a Supabase project, managed by Lovable). Options:

- **A. Keep Lovable Cloud** — ready now; I can apply migrations, test RLS and build end-to-end here.
- **B. Your own Supabase** — Lovable documents connecting an external Supabase only for projects without a backend. Since Cloud is on here, the practical routes are: (1) remove Cloud (More → Database → Manage → Settings → Remove; it is empty, nothing is lost) and then connect yours in Settings → General → External Supabase, or (2) remix the project from the version before Cloud and connect yours there. With your own project I'll also need to see your existing auth/profile tables before final SQL.

## 3. Architecture
```text
Browser (Yaarzo UI)
  ├─ hooks: useRoomMessages, usePolling, usePresence, useTyping, useGuestSession
  │      └─ AJAX → server functions (src/lib/chat/*.functions.ts)
  │             ├─ verify caller: Supabase session  OR  guest cookie (hashed token)
  │             ├─ check room access / mute / ban / block
  │             └─ read/write Postgres (rate-limit trigger, idempotency key)
  └─ Realtime broadcast: typing indicators only (ephemeral, nothing stored)
```
- **History:** newest 50 on open; "load older" by `seq` cursor (`before_seq`).
- **Sending:** browser makes a `client_message_id` → states pending / sent / failed; server returns the stored row; a retry with the same id never duplicates (unique index).
- **Polling:** active room only, `after_seq` cursor, 2.5 s visible / 15 s hidden tab, exponential backoff to 30 s on errors, cancelled on room switch, catch-up on tab return.
- **Presence:** heartbeat every 25 s; "online" = seen in last 60 s.
- **Guests:** nickname + gender → random token in HttpOnly cookie, only its hash stored; 24 h expiry; lobby/public rooms with `allow_guests`; never DMs or private rooms; 5 msgs / 10 s.
- **Sign-in for registered users:** email/password + Google (needs your OK on methods).

## 4. Proposed database (see attached SQL)
Tables: chat_rooms, chat_room_secrets, chat_room_members, chat_conversations, chat_conversation_members, chat_messages, chat_message_reactions, chat_message_reads, chat_user_presence, chat_user_blocks, chat_reports, chat_moderation_actions, chat_guest_sessions, chat_attachments, chat_staff_roles.
- Additive only, all prefixed `chat_`, no changes to other tables.
- Browsers get **read-only** access scoped by RLS; all writes go through server checks.
- Room passwords and guest tokens are never readable from the browser.
- Starts with one "Global Lobby" room.

## 5. Build order after approval
1. Apply migration → 2. sign-in + guest sessions → 3. lobby messages (send/history/poll) → 4. presence + Members panel → 5. rooms list, join/leave, private rooms → 6. DMs, unread, read receipts, typing → 7. replies, reactions, report, block, moderator tools → 8. RLS + logic tests, build.
