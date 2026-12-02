# Roadmap

- [x] Load security scan results and fix the selected issues
  - [x] RLS tautology on `profiles` — replaced `USING (true)` with a scoped predicate (own profile, staff, shared room, DM partner); verified with a live test and a re-scan
  - [x] Leaked-password protection (`password_hibp_enabled`) — reported to the user; must be switched on by hand in the Supabase dashboard, cannot be changed from here
- [x] Check the reported TypeScript errors against this project — none of them come from this codebase (`src/App.tsx`, `src/main.tsx`, `src/pages/*` do not exist; `src/lib/utils.ts` line 2 is an import; `PropsWithChildren` appears nowhere; build is clean)

## Yaarzo restoration + Chat V5 wiring
- [x] Restore the original Yaarzo app (chat screen, themes, admin console, chat settings) from the uploaded archive
- [x] Wire chat to V5: rooms, history, sending with retry, guests, presence, DMs, reactions, read pointers, reports, blocks
- [x] Private topic subscriptions, typing, event handlers and polling fallback — hosted typing verified; database message/reaction doorbells remain unverified
- [ ] Image attachments — needs the private `chat-attachments` storage bucket (not created; storage changes need approval)
- [x] Room moderation tools — owner mute verified; database validates rank and target
- [ ] Turn on Leaked password protection in Supabase (user)

## Resume request (prompt4709)
- [x] Finish profile/settings, membership, moderation, message editing/replies/history and live event wiring without changing database configuration
- [x] Verify Supabase login, guest sign-in, private access and chat with real inputs — 22 live checks passed
- [x] Run tests and lint; check automatic typecheck/build results; report exact limitations
  - 10 unit/regression tests passed; automatic build/typecheck OK; changed chat lint has 0 errors and 1 warning
  - Full-project lint still reports imported/generated formatting errors; not weakened or suppressed
- [ ] Live Admin Settings write/audit verification — no admin account exists; creating roles requires separate authorization
- [ ] Email signup confirmation — requires a real inbox owner to complete verification
- [ ] Hosted database message/reaction doorbell delivery — not observed; safe polling works

## Final closure (task9709)
- [ ] Verify confirmation and unconfirmed sessions; finish password recovery compatibility (real inbox test awaits user's address)
- [ ] Verify admin rejection and inspect role checks; authorized admin/moderator tests require approved roles
- [ ] Recheck hosted message/reaction delivery, authorization, duplicates and cleanup without changing Realtime settings
- [ ] Inspect attachment contracts; uploads await approval for missing private storage
- [ ] Fix editable lint failures; preserve generated files and report remaining lint failures
- [ ] Run regressions, inspect automatic build/typecheck, and record exact results and continuation checkpoint
