# Chatrooms-first entry and navigation

## Behavior

- `/` remains the logged-out public homepage. Before rendering it, the existing Supabase client verifies the current user with `getUser`; a verified registered user is sent to `/chatroom` with history replacement. A neutral opening state prevents a public-homepage flash.
- Public Sign In and Join Free links open `/account?mode=signin` or `/account?mode=signup`, reusing the existing account form and provider handlers, not a duplicate authentication system. A verified session after login or registration opens Chatrooms.
- Email confirmation remains required when the provider returns no registration session. The confirmation destination is `/chatroom`; no account is treated as authenticated merely because registration returned successfully.
- Legacy `/chatroom?account=signin` links redirect to the public account page. `/chatroom?account=signup` remains a valid registration deep link.
- Guest Chatrooms menus offer a single Create account entry, with no Sign In tab or action. Profile/settings access preserves the existing nickname-based guest join and guest-session exit. Existing guests can open registration without first ending their guest session.
- Registered Chatrooms account controls show Logout, retain profile/settings controls, and do not render login or signup forms. Successful registered logout cancels and clears private queries, uses the existing secure sign-out and identity teardown, then replaces navigation with `/`. Failed logout does not falsely redirect.
- Other valid social/admin/chat deep links are not globally redirected. Existing server-side authorization, transport, messages, roster and private-state identity fences remain in place. Back to Chatrooms after logout can show only its existing guest-accessible view, not authenticated content.

## Checks

- Focused account/entry/logout tests cover session verification, no homepage flash, login/logout revisions, rejected sessions, guest joining and registration, confirmation-required signup, public login, registered-only controls, failed logout, cache teardown order and history replacement.
- Real browser checks at 1280×1800 and 390×844 passed: public homepage, reusable login/signup, legacy login deep link, signup-only Chatrooms account menu and drawer, guest joining, guest message send and persisted reload, own-message deletion, guest exit, public homepage and refresh. No page errors observed; test messages deleted and guest sessions ended.
- Final `bun run test --maxWorkers=1`: 210 tests passed across 40 files, including 12 new account/entry/logout tests. Automatic compilation is clean after the final source changes.
- Changed-file lint: 0 errors, 2 existing `react-refresh/only-export-components` warnings in the chat context. `git diff --check` passed. No full-project lint-clean claim is made.
- Desktop/mobile account navigation was rerun after adding identity-loading protection; both checks passed.

## Limitations

- No authorized registered-user credentials/session were available for live browser login, confirmation-email completion, registered logout/back/refresh, registered messaging or admin checks. Unit regressions exercise those navigation and teardown rules with mocked provider results; they are not live provider verification.
- No Grupo PHP integration exists in the inspected source; no external Grupo service was changed or claimed as verified.
- Database schemas, policies, SQL, secrets, storage, production settings and deployment were not changed.
- The reported `src/lib/utils.ts` overload issue does not match the current typed `cn` helper; current compilation is clean and that file was left unchanged.

## Exact changed files

- `src/components/chat/public-entry.tsx`
- `src/components/chat/chat-context.tsx`
- `src/components/chat/chat-parts.tsx`
- `src/components/chat/yaarzo-screen.tsx`
- `src/components/chat/AGENTS.md`
- `src/components/landing/yaarzo-landing.tsx`
- `src/components/landing/AGENTS.md`
- `src/hooks/use-yaarzo-chat.ts`
- `src/routes/index.tsx`
- `src/routes/account.tsx`
- `src/routes/chatroom.tsx`
- `src/routeTree.gen.ts` (automatically regenerated)
- `src/test/chatrooms-entry.test.tsx`
- `src/test/chatrooms-account.test.tsx`
- `src/test/chatrooms-logout.test.tsx`
- `src/test/branding-preview.test.tsx` (wait for asynchronous object-URL cleanup rather than asserting before the effect runs; no branding behavior change)
- `roadmap.md`
- `yaarzo-chatrooms-entry-report.md`

Project memory separately records the user's ongoing navigation requirements.