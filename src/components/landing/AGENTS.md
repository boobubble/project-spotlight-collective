# Public landing page

- Keep landing content here and scope styles/tokens to `.yaarzo-landing` to avoid changing the authenticated app.
- Label illustrative content and unavailable features; never invent public counts, XP, activity or testimonials.
- Landing entry opens the in-page auth popup, which calls the shared account actions in `src/lib/auth/account-actions.ts` and the chat guest join; opening or switching views never navigates or creates a session, so only a submit has side effects.
- Guest names carry a browser-generated tag inside the existing nickname rule; the server remains the authority on uniqueness.
