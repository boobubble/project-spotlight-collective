# Yaarzo restoration — continuation report

## Result
**Ready:** Application-side restoration and safe improvements are verified locally: 51 tests pass; all 41 administrative destinations render.

**Still needed:** Authorized signed-in and two-user checks, missing attachment infrastructure, production contracts for preview-only modules, generated-file formatting, and separately authorized production verification. The migration is not fully verified or complete.

This report updates the previous restoration report and current capability ledger. No backend project, schema, policies, grants, functions, triggers, Auth/Realtime/Storage settings, secrets, production records, domains or deployments were changed. Nothing was published. Target dependency versions and generated integrations remain intact.

## Safe improvements completed
- Same-account refreshes now preserve the selected conversation; an identity change still clears private state.
- Duplicate same-user sign-in/token refresh events no longer unnecessarily reset the application; scheduled auth work is cleaned up on unmount.
- Realtime setup rejects a session belonging to another identity; late callbacks cannot modify a newer identity's state. Existing polling/reconnect fallback and channel cleanup remain available.
- Attachment signed links use the browser-accessible storage origin, retain the signature, expire as intended and ignore late results from a previous attachment. Destructive orphan cleanup remains disabled: a separate association check cannot make cross-instance deletion safe.
- Administrative settings and audit caches are scoped to the current auth revision. Old mutation responses cannot overwrite a newer session. Audit failures/loading are distinct from an empty audit trail; room guest-access save errors are shown.
- The Create Chatroom dialog closes with Cancel; user action menus work with the keyboard. Collapsed navigation links retain accessible names; the mobile menu supports Escape and makes offscreen navigation inert.
- Unimplemented preview controls are disabled instead of suggesting a production action succeeded. Tabs wrap on mobile; the Direct Messages heading no longer displays a remembered room title.

## Verification
| Check | Observed result |
|---|---|
| Complete regression suite | 51 tests in 16 files passed |
| Application-source lint | Zero errors; eight existing fast-refresh warnings |
| Full project lint | Blocked by 1,194 formatting errors in generated integration files; those files were not edited |
| Automatic compilation | Latest checked entry: build OK at 2026-12-02T11:31:34Z |
| Original administrative destinations | All 41 rendered with a heading and no generic page error |
| Page metadata | All 13 content route files contain required Yaarzo title, description and sharing metadata; no duplicate literal titles |
| Dialog and keyboard actions | Cancel closes the dialog; Enter opens user action menus; Escape closes the mobile menu |
| Mobile layout | 390×844 viewport checked; wrapped tabs, fully visible menu and no horizontal overflow on tested chat/moderation/settings pages |
| Recovery boundary | A user-controlled `#type=recovery` marker did not expose the new-password form |
| Browser runtime | No page runtime errors during the interaction pass |
| Signed-in production behavior | Not verified: no authorized session could be supplied for this user-managed backend |

The first immediate Cancel-count assertion ran during the exit animation; the locator assertion now waits for removal and passes. Mobile menu screenshots likewise wait for its opening animation. These timing adjustments do not hide an application failure.

Tests cover identity reset and same-account preservation, refreshed bearer attachment and signed-out omission, provider-bound recovery, admin cache isolation, stale attachment links and expiry, Realtime fallback/cleanup, history reconciliation, persisted acknowledgments, attachment validation and access checks. Mocked tests are local evidence, not proof of hosted delivery, sign-in or storage.

## Read-only hosted findings
- `storage.buckets` contains **zero buckets**. The required private `chat-attachments` bucket is absent, so live image uploads/retrieval cannot be claimed working.
- `public.user_roles` contains **zero rows**. Positive global administrator/moderator checks require an appropriately authorized account; no role was assigned.
- Relevant chat/profile/role tables, storage objects and Realtime messages have RLS enabled. Existing policy and helper definitions were inspected without changing them.
- Existing callable-function grants were inspected: anonymous callers lack execute access to public `chat_*` functions; most mutation operations are restricted to the server's privileged path, while caller-scoped administrative helpers require authenticated authorization.
- A direct helper invocation was denied to the diagnostic actor. Its returned authorization result was **not** measured; inspected definitions and grants must not be confused with an end-to-end permission test.
- Live message creation, two-user private-room/DM isolation, moderation, typing, unread delivery, private signed-link access and real email recovery remain unverified. No production test writes were performed.

## Community and administrative inventory
The original archive's community/admin implementations were retained; no additional complete production implementation was found to restore. Chat, profiles and roles have supplied application contracts. Feed, poetry, wallet and other preview-only services lack supplied production contracts. Existing illustrative pages remain visibly previews; disabling unsupported controls does not turn them into complete services.

Completing those services needs approved existing service/table contracts or separate authorization for new infrastructure. The task's protected-infrastructure restriction prevents inventing or provisioning them here.

## Remaining actions
1. Provide an authorized existing account session through the supported sign-in mechanism to check refresh/logout, own-record access, cross-user denial and positive admin/moderator behavior. Real verification/recovery requires the account owner's inbox interaction; passwords are not requested in chat.
2. Separately authorize the missing private attachment bucket and its policies before checking a real upload/send/read flow. Keep byte deletion disabled until atomic shared coordination is available.
3. Verify room/DM messages, typing, unread counts, reconnect and cleanup using two authorized users.
4. Supply the original production contracts for preview-only community/admin modules, or authorize their infrastructure separately.
5. Have the integration owner regenerate/format the managed files to clear full-project lint; application-source lint is already error-free.
6. Authorize separate production verification/cutover if desired later. Publishing is prohibited for this task.

## Reported TypeScript diagnostic
`src/pages/Index.tsx` does not exist in the restored TanStack application, and `errorDetail` has no occurrence in current `src`. No fictional legacy page or `HTMLElement` extension was added. The supplied diagnostic therefore cannot be reproduced against this checkout; the current automatic compilation succeeds.

## Workflow
The **migrate-external-project** workflow shaped the source comparison, preservation boundaries and capability tracking. Historical checkpoints were treated as evidence to retest, not proof of current success. No database/authentication migration or provider replacement was attempted because the existing user-managed connection is explicitly protected.
