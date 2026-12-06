# Feed reference match and security review — 2026-12-06

## Specific mismatches addressed
Before: 56px header, duplicate page heading bar, oversized Feed title and signed-out gap, no supporting column, sidebar hierarchy unlike reference, no account dropdown.
After: 70px navigation, duplicate Feed bar removed, compact welcome banner, composer and filter bands, three-column composition, right-hand progress/friends/live/community/topic widgets, reordered existing sidebar, bottom Create Post, account menu and notification/message controls. Mobile stacks the reading column and expands community highlights on demand.

At 1365×768 the current reading column is approximately 680px, support column 340px, left sidebar 240px (260px on larger desktops); gaps 16–20px. At tablet width the support column collapses before reducing readability. Top search remains an existing disabled search control on wide screens; no fake global search service added.

## Remaining reference differences
This is closer in layout, not pixel-identical. The screenshot's scenic bitmap, real story carousel, sample media post, verified status, follower/mutual counts, check-in level formula and rewards are not available as supported records/features. The compact scene is code-drawn, not the screenshot's artwork. Stories, Following, polls, unsupported photo/video/feeling actions, made-up unread badges and premium payments were not fabricated. Financial wallets and games remain permanently excluded. Actual post cards continue rendering only authorized loaded records; signed-out state displays an honest account prompt. Existing public URLs, profile fields, V5 chat and permissions are preserved; no Grupo PHP code exists to modify.

## Verification
- 127 tests across 27 files pass. Post draft retry and unavailable-service tests now exercise the new composer entry; no behavioral assertions removed.
- Changed-source ESLint: 0 errors/warnings.
- Full ESLint: 1,705 generated Supabase integration formatting errors and 8 existing warnings; generated files/rules untouched.
- Automatic build OK (latest observed 08:14:55 UTC). No manual production build/typecheck run under platform rules.
- Before/after desktop screenshots captured at reference 1365×768; final tablet 1036×551/mobile 390×844 screenshots inspected. No horizontal overflow/runtime exceptions. Account dropdown/form, composer sign-in prompt, desktop Create Post, mobile support expansion and notifications navigation verified.
- Signed-in Feed/widgets/post readback unavailable: session tool refuses tokens for user-managed Supabase. No claims of signed-in/persisted social verification.
- Leaf titles/descriptions/social metadata remain present; no absolute image was added.

## Security findings (loaded, not cleared)
Current scan: known-leaked-password protection off; chat-attachment SELECT flagged error; chat-attachment INSERT flagged warning. Code/deep/dependency scans are stale; no overall security-clean claim.

Read-only hosted inspection found:
- chat-attachments bucket is now private, allows png/jpeg/webp/gif, limits files to 5MiB. Earlier reports that it was missing are historical and superseded.
- SELECT `yaarzo_chat_attachment_read` requires an existing attachment joined to a nondeleted message. Both referenced tables have RLS; attachment access follows message visibility, and message access calls room/DM helpers bound to current `auth.uid()`, plus caller block filtering. This is a transitive caller binding, not an owner-only use case, but unrelated-user signed-in download tests are still required.
- INSERT `yaarzo_chat_attachment_upload` explicitly requires names matching `^u/<auth.uid()>/UUID.(png|jpg|webp|gif)$`. The warning may miss this nested path expression; real unauthorized path tests remain unverified.

Neither finding was marked fixed or ignored. The latest uploaded brief expressly forbids storage policy/schema/Auth changes, so no live security mutation was made. Do not replace shared-message reads with owner-only access without verifying recipients still see authorized attachments. Known-leaked-password protection must be enabled by the owner in Supabase Dashboard. These restrictions and unavailable authorized sessions are the remaining security blockers.

## Modified files
- src/components/social/feed-dashboard.tsx (new)
- src/components/social/workspace.tsx
- src/components/chat/yaarzo-screen.tsx
- src/styles.css
- src/test/social-workflows.test.tsx
- AGENTS.md
- roadmap.md
- .lovable/reviews/yaarzo-completion.md
- yaarzo-feed-reference-report.md

No SQL, migrations, credentials, dependency versions, providers, storage settings or deployment changed. The reported toggleOpen JSX error is absent from current source; src/lib/utils.ts is the unchanged clsx/twMerge helper.
