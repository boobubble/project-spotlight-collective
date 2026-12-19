import type {
  SeoPageDraft,
  SeoQualityIssue,
  SeoQualityMetrics,
  SeoQualityResult,
} from "./types";

const MIN_CONTENT_WORDS = 220;
const MIN_INTRO_CHARACTERS = 120;
const MIN_SECTION_CHARACTERS = 80;
const MIN_EVIDENCE_CHARACTERS = 60;
const NEAR_DUPLICATE_THRESHOLD = 0.82;

function normalize(value: string): string {
  return value
    .normalize("NFKC")
    .toLocaleLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim()
    .replace(/\s+/g, " ");
}

function words(value: string): string[] {
  return normalize(value).split(" ").filter(Boolean);
}

function wordCount(value: string): number {
  return words(value).length;
}

function similarity(left: string, right: string): number {
  const a = new Set(words(left));
  const b = new Set(words(right));
  if (a.size === 0 || b.size === 0) return 0;
  let intersection = 0;
  for (const token of a) if (b.has(token)) intersection += 1;
  return intersection / (a.size + b.size - intersection);
}

function contentText(draft: SeoPageDraft): string {
  return [draft.introduction, ...draft.sections.map((section) => section.body)].join(" ");
}

function addIssue(
  issues: SeoQualityIssue[],
  code: SeoQualityIssue["code"],
  message: string,
  comparedSlug?: string,
): void {
  issues.push({ code, message, blocking: true, ...(comparedSlug ? { comparedSlug } : {}) });
}

/**
 * Deterministic pre-publication gate. This is an editorial safeguard, not a
 * claim that Google uses these exact word-count or metadata-length thresholds.
 */
export function evaluateSeoDraft(
  draft: SeoPageDraft,
  existing: readonly SeoPageDraft[] = [],
): SeoQualityResult {
  const issues: SeoQualityIssue[] = [];
  const body = contentText(draft);
  const metrics: SeoQualityMetrics = {
    wordCount: wordCount(body),
    sectionCount: draft.sections.length,
    evidenceCount: draft.evidence.length,
  };

  if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(draft.slug)) {
    addIssue(issues, "invalid_slug", "Slug must be lowercase kebab-case without a leading or trailing slash.");
  }

  if (
    draft.market.scope === "country" &&
    (!draft.market.countryCode || !/^[A-Z]{2}$/.test(draft.market.countryCode))
  ) {
    addIssue(issues, "invalid_market", "Country pages require a valid two-letter country code.");
  }

  if (
    draft.market.scope === "city" &&
    (!draft.market.countryCode ||
      !/^[A-Z]{2}$/.test(draft.market.countryCode) ||
      !draft.market.cityName?.trim())
  ) {
    addIssue(issues, "invalid_market", "City pages require a country code and a named city.");
  }

  if (
    draft.title.trim().length < 30 ||
    draft.title.trim().length > 65 ||
    draft.metaDescription.trim().length < 70 ||
    draft.metaDescription.trim().length > 170
  ) {
    addIssue(
      issues,
      "invalid_metadata",
      "Title must be 30–65 characters and meta description 70–170 characters under the current editorial standard.",
    );
  }

  const primary = normalize(draft.primaryKeyword);
  if (!primary || !normalize(draft.title).includes(primary) || !normalize(draft.h1).includes(primary)) {
    addIssue(
      issues,
      "keyword_missing_from_heading",
      "The primary keyword must appear naturally in both the title and H1.",
    );
  }

  if (draft.introduction.trim().length < MIN_INTRO_CHARACTERS) {
    addIssue(issues, "thin_introduction", "Introduction needs enough substance to explain the page's distinct user value.");
  }

  if (draft.sections.length < 3) {
    addIssue(issues, "insufficient_sections", "At least three substantive content sections are required.");
  }

  if (draft.sections.some((section) => section.heading.trim().length < 4 || section.body.trim().length < MIN_SECTION_CHARACTERS)) {
    addIssue(issues, "thin_section", "Every section needs a meaningful heading and substantive body copy.");
  }

  if (metrics.wordCount < MIN_CONTENT_WORDS) {
    addIssue(issues, "thin_content", `Content has ${metrics.wordCount} words; the editorial minimum is ${MIN_CONTENT_WORDS}.`);
  }

  const firstPartyKinds = new Set(["product_feature", "first_party_data", "community_activity"]);
  if (!draft.evidence.some((item) => firstPartyKinds.has(item.kind) && item.description.trim().length >= MIN_EVIDENCE_CHARACTERS)) {
    addIssue(
      issues,
      "missing_first_party_value",
      "At least one concrete Yaarzo product feature, first-party data point, or genuine community activity must support the page.",
    );
  }

  if (
    draft.market.scope === "city" &&
    !draft.evidence.some((item) => item.kind === "local_context" && item.description.trim().length >= MIN_EVIDENCE_CHARACTERS)
  ) {
    addIssue(
      issues,
      "missing_local_evidence",
      "City-targeted pages require verified, useful city-specific context; changing only the city name is not sufficient.",
    );
  }

  if (draft.evidence.some((item) => item.description.trim().length < MIN_EVIDENCE_CHARACTERS)) {
    addIssue(issues, "invalid_evidence", "Evidence descriptions must be specific and sufficiently detailed.");
  }

  if (
    draft.ctaLabel.trim().length < 3 ||
    draft.ctaLabel.trim().length > 60 ||
    !/^\/(?!\/)/.test(draft.ctaHref) ||
    /^\/admin(?:\/|$)/.test(draft.ctaHref)
  ) {
    addIssue(issues, "invalid_cta", "CTA must have a clear label and a safe same-origin public path.");
  }

  for (const candidate of existing) {
    if (candidate.slug === draft.slug) {
      addIssue(issues, "duplicate_slug", "This slug already exists in the SEO inventory.", candidate.slug);
    }

    const sameMarket =
      candidate.market.countryCode === draft.market.countryCode &&
      candidate.market.cityName === draft.market.cityName &&
      candidate.market.locale === draft.market.locale;

    if (sameMarket && candidate.searchIntent === draft.searchIntent && normalize(candidate.primaryKeyword) === primary) {
      addIssue(
        issues,
        "keyword_cannibalization",
        "Another page already targets the same primary keyword, market and search intent.",
        candidate.slug,
      );
    }

    if (candidate.market.locale === draft.market.locale && normalize(candidate.title) === normalize(draft.title)) {
      addIssue(issues, "duplicate_title", "Another page already uses this title in the same locale.", candidate.slug);
    }

    if (
      candidate.market.locale === draft.market.locale &&
      similarity(contentText(candidate), body) >= NEAR_DUPLICATE_THRESHOLD
    ) {
      addIssue(
        issues,
        "near_duplicate_content",
        "Content is too similar to an existing page in the same locale.",
        candidate.slug,
      );
    }
  }

  return { publishable: issues.length === 0, issues, metrics };
}
