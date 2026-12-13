# Chatroom layout correction

## Changed files
- `src/components/chat/yaarzo-screen.tsx`: compact header, single visible chat navigation toggle, flexible height hierarchy, visual viewport height after mount, tablet/mobile overlays below 1024px.
- `src/components/chat/chat-parts.tsx`: unrestricted message/composer width, shrinking textarea, readable mobile font, wrapping author metadata and long words; supporting composer notices share full width.
- `src/styles.css`: chatroom-scoped geometry, safe-area insets, 44px header/toolbar/composer controls, independent history scrolling, bounded drawer widths.
- `src/components/chat/AGENTS.md`: persistent presentation-only layout rules.
- `roadmap.md`: verification and remaining limits.
- This report.

## Verification
- Browser: 320, 375, 390, 430, 768, 1024, 1366 and 1920px. Compact header; no horizontal page overflow; desktop both-open/left-closed/right-closed/both-closed geometry; mobile drawer close controls and backdrop; aligned composer.
- Real guest: send and reload an authoritative message, long-word wrapping, 1920px unrestricted history after closing both sidebars, 390x420 reduced-height focused composer, own-message deletion, guest sign-out. No page errors.
- All 198 tests across 37 files pass. Changed-file lint clean. Full-project lint was run and reports 1,710 existing errors and 12 warnings in unrelated files, including generated integration types; these were left unchanged. Automatic build OK after final presentation edits.

## Limits
- Physical iOS/Android keyboard behavior requires device verification; reduced-height viewport passed, but desktop Chromium cannot reproduce an actual mobile keyboard.
- Registered-user DMs, attachments, moderation and notifications were not browser-tested; their service calls and permissions were unchanged.
- No Grupo PHP integration was found in this project's source; the existing V5 chat integration was preserved, not replaced or simulated.
- The first browser attempt left one guest test message (`Layout verification 2026-12-13 …`) after its confirmation locator failed and its guest session ended. The subsequent test message was successfully deleted through its owner's UI. No privileged cleanup was attempted.
- `src/main.tsx` is absent in this TanStack project; the supplied diagnostic does not identify an existing file.
- No schema, RLS, SQL, secrets, authentication, infrastructure or deployment changes.
