# Branding

- Centralize supported brand rendering through BrandLogo and DEFAULT_BRAND so a future acknowledged public setting has one source of truth.
- Logo preview bytes and object URLs stay local, are generation-fenced and released; previews never change the active brand.
- Verify platform admin through caller-scoped current_user_has_role before showing controls; logo saving stays unavailable until separately approved persistence/storage exists.
- The favicon is its own setting: an allowlisted social_configuration flag plus one service-written PNG, served by /api/public/favicon with the save time as version; it never reads or writes the logo.
- Favicon uploads are rasterized to a 48px PNG in the browser and re-validated as PNG on save and on serve; SVG or ICO bytes are never stored.
