# Yaarzo Autonomous SEO Agent

## Objective

Build an autonomous, server-side SEO workflow for Yaarzo that discovers and validates search opportunities, creates genuinely useful landing pages, checks technical SEO, publishes approved-quality pages through a controlled deployment workflow, and learns from Search Console performance.

Target inventory: 1,500–2,000 qualified pages. This is a ceiling/roadmap target, not a quota. The agent must prefer fewer useful pages over thin or repetitive pages.

## Current repository baseline

- Application: TanStack Start, React 19, Vite, TypeScript.
- Hosting: Vercel; current repository config selects bom1.
- Existing admin area: `/admin`; its parent route applies noindex.
- Existing public home route has page metadata; there is no SEO content inventory or SEO agent module in this repository at baseline.
- Supabase is connected, but database schema/migrations are Lovable-managed. This implementation must not edit generated Supabase files, migrations, secrets, or hosted infrastructure.

## Operating model: full autonomous

The intended steady-state workflow is:

1. Discover: collect candidate keywords and search intent from authorized research sources and first-party product knowledge.
2. Cluster: group by intent, market, language and topic; detect cannibalization against existing public routes and candidate pages.
3. Plan: create page briefs only where Yaarzo can satisfy a distinct user need.
4. Draft: generate original page content using the configured Lovable AI gateway from server-only code.
5. Validate: run deterministic metadata, content, uniqueness, evidence, internal-link and route checks.
6. Publish: publish only passing pages using a versioned content manifest and a deployment-safe publishing adapter.
7. Observe: ingest Search Console performance through an explicitly connected integration; prioritize updates based on impressions, clicks, CTR and position.
8. Improve: refresh or consolidate pages when evidence supports it; retain audit history and rollback capability.

## Non-negotiable safeguards

- No direct browser-side AI calls and no AI credentials in client bundles.
- Do not edit `supabase/migrations/`, generated Supabase clients/types, database schema, storage, auth settings, or secrets.
- Do not add or modify Vercel production cron/deployment configuration as part of the foundation.
- Keep private/admin/member routes out of the public SEO inventory and sitemap.
- Never publish a keyword permutation, doorway page, placeholder, unsupported local claim, fabricated statistic, fake testimonial, or copied/reworded competitor content.
- A city-targeted page requires real city-specific context and a useful reason for a visitor in that location to use Yaarzo.
- AI output is untrusted input. Validate and sanitize it before it reaches the content store or public renderer.
- Use an idempotent job key, bounded batch sizes, retries with backoff, per-run budget limits, and an immutable audit record before enabling scheduled execution.
- Production publishing, Search Console access, AI gateway calls, and scheduling remain disabled until their exact integration contracts and credentials are available and verified.

## Implementation phases

### Phase 1 — Domain foundation (started)
- Define typed page/market/evidence contracts.
- Add deterministic quality gates for thin content, duplicate slugs, keyword cannibalization, weak first-party value and missing local evidence.
- Add unit tests for passing and rejected drafts.
- Keep all changes isolated on `feature/yaarzo-autonomous-seo-agent`.

### Phase 2 — Research and planning
- Add provider-neutral research adapters and keyword clustering.
- Import verified first-party Yaarzo features and existing public routes.
- Produce a 1,500–2,000 candidate roadmap only after deduplication and intent validation.

### Phase 3 — AI drafting and review
- Integrate through the Lovable-managed AI gateway from server-only code.
- Add prompt versioning, output validation, retry controls and budget ceilings.
- Store drafts only after the database contract is approved through Lovable.

### Phase 4 — Public page rendering and technical SEO
- Add server-rendered, indexable public landing pages with unique title, description, canonical, Open Graph, structured data where appropriate, and contextual internal links.
- Generate sitemap entries only for published, indexable, canonical pages.
- Keep admin, auth, member and utility routes noindex.

### Phase 5 — Autonomous operations
- Add a scheduler only after the hosting/runtime and quota model are confirmed.
- Add Google Search Console integration only after explicit connection and property verification.
- Add dashboards, run logs, failure alerts, rollback and automatic refresh policies.
- Enable production publishing only after staging verification and explicit production authorization.

## Completion criteria

- Every published page has a distinct search intent and defensible first-party value.
- No duplicate canonical URLs, slugs, or target keyword collisions.
- Quality-gate and regression tests pass.
- SSR HTML exposes page content and metadata without requiring client-side rendering.
- Sitemap includes only valid public canonical pages.
- Failed or uncertain jobs remain drafts and never silently publish.
- Production changes are traceable, reversible and authorized.
