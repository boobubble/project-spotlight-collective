# Review of db/proposals 01–05 (read-only; nothing executed)

Live state checked: no social_*/yaarzo_* objects exist (no conflicts), 0 storage buckets, 0 storage policies, 1 user_roles row, chat_private.is_restricted and current_user_has_role exist.

## Findings
| # | Proposal | Severity | Issue |
|---|---|---|---|
| 1 | 01 | High | Competition settlement and adjust-wallet write coins to social_ledger: an unapproved financial model. Ship with wallet actions disabled until approved. |
| 2 | 01, 03 | Medium | `IF chat_private.is_restricted(...) THEN` lets a NULL result through (fails open); other call sites use `IS NOT FALSE`. Make them consistent. |
| 3 | 02 | Medium | INSERT policy lets any signed-in user write bytes straight to their own prefix, skipping server image-signature checks. Uploads already go through the server (service role), so the policy can be dropped. |
| 4 | 02 rollback | Medium | It revokes `yaarzo_can_upload_chat_attachment()`, which 02 never creates, so the rollback fails inside its transaction. |
| 5 | 01 | Medium | Row visibility walks up to 16 ancestors through several security-definer calls per row: likely slow feeds. Load-test before production. |
| 6 | 05 | Medium | Admins can grant admin to anyone with no second approval; the target's ban status is not checked. |
| 7 | 01 | Low | social_flag() exposes configuration flags to every signed-in user; social_visible_xp() exposes other users' XP (intended?). |
| 8 | 01 | Low | social_requests and social_rate_windows grow forever; no cleanup. |
| 9 | all | Low | Hardcoded 60/min rate limit conflicts with the rule that limits live in settings tables. |

No anonymous access anywhere: every table grants SELECT only to authenticated, no direct writes, all writes via audited RPCs that derive the caller from auth.uid().
Rollbacks: 01 drops all social data (export first); 02–05 keep data and roles.
DEV safety: fine on a disposable copy after fixing 2 and 4; not on the hosted project yet.

## Order
02 (after bucket, with 3+4 fixed) → 01 (wallet disabled, 2 fixed) → 03 → 05 → 04.
