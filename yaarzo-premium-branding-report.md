# Premium homepage and branding review

## Result

The current page retains every section, copy, working link, sample-content label and feature-availability statement. Presentation now has brighter cinematic ambient lighting, richer glass surfaces, layered borders/shadows, stronger heading hierarchy and CTA depth, more pronounced section separation and refined chat-preview lighting. All styling stays scoped to the landing page except the shared logo geometry and the admin preview surface.

## Admin usage and current limitations

Open `/admin/branding`, or Admin → Platform → Branding / Logo Settings. Signed-out users see the existing account sign-in link. Signed-in users must pass the caller-scoped `current_user_has_role('admin')` check before seeing any file controls. Verified administrators can select PNG, JPEG or WebP files up to 2 MiB, preview desktop/mobile/compact sizes, replace the local preview and clear it. Signature validation and actual browser decoding reject invalid images, with a 40-million-pixel decoded-image limit. Aspect ratio is preserved through `object-fit: contain`; no fixed source ratio is required. Broken images fall back to the existing Yaarzo mark.

Save and Restore Default are explicitly disabled, not simulated. The active logo stays unchanged; previews never upload files, persist settings, or update the public website. Preview object URLs and bytes stay in the browser and are released on replacement/unmount; late completions are generation-fenced.

The requested **Glossy 3D Yaarzo Logo.webp is absent** from available uploads. Upload it to set the real default. The current default remains the existing heart-handshake mark, matching the existing SVG favicon. No logo generation or invented substitute was used.

## Storage/persistence audit and approval needed

Read-only hosted inspection confirmed that `yaarzo_admin_catalog` and `yaarzo_save_admin_catalog` do not exist. The only bucket is private `chat-attachments`, limited to 5 MiB image files. Its insert policy permits authenticated user-scoped chat paths; its read policy requires an attachment associated with a non-deleted chat message. It is not suitable for publicly readable brand files or administrator-only logo changes.

Global saving therefore awaits separate approval for:
- Logo-only public storage with administrator-only writes, image type/size validation and immutable object paths.
- Persisted public branding settings, with narrow safe public reads and administrator-only versioned writes.
- A verified server-side publication sequence that preserves the previous active logo until successful upload and acknowledged setting update, plus conflict handling and default restoration.

No schema, RLS, storage configuration, SQL, secrets, credentials or deployment changes were made. No new public/logo persistence endpoint exists. Future global reads and favicon updates require that approved contract; the existing shared default configuration is source-controlled, not falsely described as a database setting.

## Centralized brand locations

`BrandLogo` and `DEFAULT_BRAND` now handle the public navbar/footer, main chat header/sidebar, account forms, password recovery and admin sidebar. Unrelated avatars and feature icons remain unchanged. Compact and wide images fit their reserved containers without cropping/stretching. No light theme was added.

## Exact changed files

- `src/components/branding/brand-logo.tsx`
- `src/components/branding/branding-settings.tsx`
- `src/components/branding/AGENTS.md`
- `src/lib/branding.ts`
- `src/lib/branding.functions.ts`
- `src/components/landing/yaarzo-landing.tsx`
- `src/components/admin/admin-shell.tsx`
- `src/components/social/admin-workspace.tsx`
- `src/components/chat/yaarzo-screen.tsx`
- `src/components/chat/chat-parts.tsx`
- `src/routes/reset-password.tsx`
- `src/styles.css`
- `src/test/branding.test.ts`
- `src/test/branding-access.test.ts`
- `src/test/branding-preview.test.tsx`
- `src/test/admin-workflows.test.tsx` (new branding service mock only)
- `roadmap.md`
- `yaarzo-premium-branding-report.md`

## Verification

- Full regression suite: **198 tests pass across 37 files**, capped at two workers.
- New tests: PNG/JPEG/WebP signatures, unsupported/forged/empty/oversized files, verified admin permission and fail-closed errors, preview replacement/clear/object-URL release, unchanged active logo, disabled saving/restoration, and broken-image fallback.
- Changed TypeScript/test lint: clean. Automatic build/typecheck: build OK.
- Browser: desktop 1280×1800 and widths 693/390/320, mobile menu and unique section anchors, no horizontal overflow, all existing landing destinations, Sign In, Join Free, Chatroom, signed-out branding denial and reduced motion. Default logo alignment verified geometrically; final desktop and poetry screenshots inspected.
- A wide 1200×200 logo is exercised in local preview tests; actual registered-admin browser upload is not verified because an authorized session is unavailable. No successful global save/restore can be tested until infrastructure is approved.
- Existing auth/session/recovery/chat handlers and generated integrations remain unchanged. No Grupo PHP code/configuration was changed; an external Grupo installation was not available for end-to-end checking.
- Existing admin navigation produces route-template warnings for pre-existing static routes; no new branding navigation warning or page exception was observed. Those unrelated links were left unchanged.

Nothing has been published or deployed.
