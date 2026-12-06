# Yaarzo Poetry Background Gallery — implementation report

**Date:** 2026-12-06 (UTC)
**Scope:** Poetry Background Gallery inside the existing Create Poetry experience. No redesign of Poetry Hub.

## 1. Images created

**25 backgrounds, all drawn in code.** The spec's top-level rule forbids AI images and
requires pure React/TypeScript, CSS and SVG only, so every wallpaper is an inline SVG scene
generated in `src/lib/social/poetry-backgrounds.ts`. No image files, no AI generation, no
binary assets in the repository, no Storage buckets, and no network requests — each scene is
a `data:image/svg+xml` URI applied with `background-image`.

## 2. Background IDs and categories

Counts match the required collection exactly: Love 4, Life 3, Friendship 3, Motivation 3,
Sadness 3, Nature 3, Social 2, Spiritual 3, General 1 — **25 total**.

| Category | Count | Backgrounds |
| --- | ---: | --- |
| Love | 4 | `love-rose-bokeh` — Romantic pink flowers with soft bokeh · `love-purple-sunset` — Purple sunset with a romantic silhouette · `love-rose-petals` — Dreamy rose petals · `love-moonlit-romance` — Moonlit romantic scenery |
| Life | 3 | `life-moonlit-lake` — Moonlit lake and starry sky · `life-quiet-road` — Quiet road under a dramatic night sky · `life-twilight-landscape` — Peaceful twilight landscape |
| Friendship | 3 | `friends-sunset` — Friends watching a sunset · `friends-silhouettes` — Silhouettes of friends together · `friends-bonfire` — Warm memories around a bonfire |
| Motivation | 3 | `motivation-golden-sunrise` — Golden sunrise over mountains · `motivation-mountain-peak` — Person standing on a mountain peak · `motivation-road-to-light` — Dramatic road leading towards sunlight |
| Sadness | 3 | `sadness-rainy-window` — Rainy window with blurred lights · `sadness-lonely-silhouette` — Lonely silhouette under a dark sky · `sadness-rain-street` — Rain-soaked empty street |
| Nature | 3 | `nature-misty-mountains` — Misty green mountains · `nature-forest-light` — Forest with morning light · `nature-ocean-sky` — Ocean under a dramatic sky |
| Social | 2 | `social-city-lights` — Artistic city lights and urban life · `social-community-silhouettes` — People silhouettes in a community setting |
| Spiritual | 3 | `spiritual-lotus-gold` — Elegant lotus with golden light · `spiritual-temple-calm` — Peaceful temple-inspired atmosphere · `spiritual-celestial-purple` — Dreamy celestial purple sky |
| General | 1 | `general-abstract-gradient` — Premium purple-blue abstract gradient with subtle particles |

No scene contains text, quotes, logos or watermarks.

## 3. What was built

- **Gallery** (`src/components/social/poetry-background-gallery.tsx`): category filters
  (All, Love, Life, Friendship, Motivation, Sadness, Nature, Social, Spiritual, General),
  a "No background" option, responsive thumbnail grid (2 columns on phones, 3 from the
  `sm` breakpoint), a small category label on each thumbnail, a glowing purple/pink border
  plus a checkmark on the selected tile, and hover lift.
- **Live preview** (`src/components/social/poetry-preview.tsx`): updates immediately as the
  title, poetry text, category, language or background changes; shows title, poetry text,
  author and tags over the chosen artwork with an automatic dark wash whose strength follows
  the background's brightness (bright 0.62, mid 0.46, dark 0.34) so the words stay readable.
- **Wiring**: both poetry surfaces now carry the picker and preview — the unified Create post
  box in poetry mode (`src/components/social/feed-composer.tsx`) and the standalone poetry
  form used for editing (`src/components/social/workspace.tsx`).
- **Card rendering**: `resolvePoetryBackground()` is forward-compatible — a poem whose stored
  background matches an id renders that artwork; every existing poem has no background and
  keeps the current card unchanged.
- **Styles** (`src/styles.css`): all new rules use the existing semantic tokens; thumbnail
  tiles use `content-visibility: auto` so off-screen tiles skip painting, and the hover
  transform is disabled under `prefers-reduced-motion: reduce`.

Existing behaviour was left alone: title/content validation, category and language fields,
the save operation, likes, comments, bookmarks, edit and delete, author information, the
post (non-poetry) composer path, Live Arena, Competitions, the sidebar, top navigation,
authentication, and Supabase settings.

## 4. Database persistence — not supported today

`social_entries` (the table behind poems) has no background column, and the `social_execute`
RPC rejects any payload key outside its whitelist, which contains no background field. The
create path also never writes the existing `image_path` column, and any payload carrying
`imagePath` is rejected with `social_media_not_enabled`.

**Consequence:** the chosen background drives the live preview and is not stored with the
published poem. Publishing itself is unchanged and still succeeds. A regression test asserts
the action contract keeps rejecting a `background` field, so the UI can never send a value
the database would refuse.

**No SQL, migration, RLS, Storage or database configuration was executed.**

### Required change (proposal only, awaiting separate approval)

```sql
-- 1. Store a stable background id, not image bytes.
ALTER TABLE public.social_entries ADD COLUMN background_id text;

-- 2. Accept the new key in the RPC payload whitelist.
--    In public.social_execute, add 'backgroundId' to the jsonb_object_keys allow-list.

-- 3. Persist it on create/edit and return it in the DTO.
--    INSERT ... (..., background_id) VALUES (..., nullif(_payload->>'backgroundId',''))
--    UPDATE ... SET background_id = coalesce(nullif(_payload->>'backgroundId',''), background_id)
--    social_entry_dto: add 'backgroundId', e.background_id

-- 4. Optional guard, so only known ids can be stored:
--    CHECK (background_id IS NULL OR background_id IN ( ...the 25 ids... ))
```

**Compatibility:** the column is nullable, so every existing poem keeps rendering exactly as
it does now. The app already resolves a stored id to its artwork, so cards light up as soon
as the change is applied — no further code change needed.

## 5. Testing and build results

- **Tests:** 142 passed (29 files), including 12 new ones in
  `src/test/poetry-backgrounds.test.tsx` — 25 total, exact per-category counts, unique ids,
  code-drawn scenes only, no embedded text or watermarks, overlay strength ordering, id
  lookup, existing-poem fallback, contract rejection of a background field, and gallery
  behaviour (25 tiles under All, filtering narrows to the right count, clicking reports the
  id, "No background" reports null, selection is marked).
- **TypeScript:** clean. **Lint:** clean on every changed file (3 pre-existing
  fast-refresh warnings in `feed-composer.tsx` only). **Build:** OK.
- **Visual check:** all 25 scenes and three preview cards were rendered in a headless browser
  and inspected; artwork paints, the selected tile shows its glow, and text stays readable on
  both a dark and a bright background.

## 6. Files changed

| File | Change |
| --- | --- |
| `src/lib/social/poetry-backgrounds.ts` | New — 25 code-drawn backgrounds, categories, lookup and overlay helpers |
| `src/components/social/poetry-background-gallery.tsx` | New — filter chips, "No background", thumbnail grid with selection |
| `src/components/social/poetry-preview.tsx` | New — live poetry card preview |
| `src/components/social/feed-composer.tsx` | Preview + gallery in poetry mode |
| `src/components/social/workspace.tsx` | Preview + gallery in the standalone poetry form |
| `src/styles.css` | Gallery, thumbnail, selection and preview styles |
| `src/test/poetry-backgrounds.test.tsx` | New — 12 tests |
| `roadmap.md` | Task recorded |

## 7. Not done

- Persistence of the chosen background — blocked on the schema change above.
- Direct user image upload — explicitly out of this phase; no bucket was created.
- Signed-in verification of the poetry dialog — no authorized session could be minted here.
