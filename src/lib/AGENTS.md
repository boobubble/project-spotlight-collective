# Social login configuration
- Social login availability comes from Supabase Auth settings with an initiation-time recheck; only explicit enabled booleans permit login, never local settings.
- Provider administration verifies caller-scoped platform-admin access and returns allowlisted non-secret DTOs; absent approved management transport means configuration stays dashboard-managed, not stored in app tables.
# Theme settings
- Resolve personal theme before the area default before dark; guest Chatrooms share public preference, while registered application preferences stay identity-scoped.
- Store theme defaults in allowlisted social_configuration boolean keys after caller-scoped admin verification; never publish other configuration or private preferences.
- Merge verified-user theme and notification edits into social_preferences with updated_at compare-and-swap retries, preventing lost unrelated settings.
# Notification tab icon
- One identity-keyed query under the "social" key prefix holds unread counts by category and the caller's switches; the tab icon derives from it only, so another account's state can never colour it.
- Count from authoritative server reads, never by incrementing on events; events and the chat unread total only trigger a recheck, which prevents duplicate counting.
