# Social login configuration
- Social login availability comes from Supabase Auth settings with an initiation-time recheck; only explicit enabled booleans permit login, never local settings.
- Provider administration verifies caller-scoped platform-admin access and returns allowlisted non-secret DTOs; absent approved management transport means configuration stays dashboard-managed, not stored in app tables.
# Theme settings
- Resolve personal theme before the area default before dark; guest Chatrooms share public preference, while registered application preferences stay identity-scoped.
- Store theme defaults in allowlisted social_configuration boolean keys after caller-scoped admin verification; never publish other configuration or private preferences.
- Merge verified-user theme and notification edits into social_preferences with updated_at compare-and-swap retries, preventing lost unrelated settings.
