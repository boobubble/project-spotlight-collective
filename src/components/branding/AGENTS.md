# Branding

- Centralize supported brand rendering through BrandLogo and DEFAULT_BRAND so a future acknowledged public setting has one source of truth.
- Logo preview bytes and object URLs stay local, are generation-fenced and released; previews never change the active brand.
- Verify platform admin through caller-scoped current_user_has_role before showing controls; saving stays unavailable until separately approved persistence/storage exists.
