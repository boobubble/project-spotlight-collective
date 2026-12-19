export type SeoSearchIntent = "informational" | "community" | "transactional" | "navigational";

export type SeoMarketScope = "global" | "country" | "city";

export type SeoEvidenceKind =
  | "product_feature"
  | "first_party_data"
  | "community_activity"
  | "local_context";

export interface SeoMarket {
  scope: SeoMarketScope;
  countryCode?: string;
  locale: string;
  cityName?: string;
}

export interface SeoEvidence {
  kind: SeoEvidenceKind;
  description: string;
}

export interface SeoContentSection {
  heading: string;
  body: string;
}

export interface SeoPageDraft {
  slug: string;
  primaryKeyword: string;
  secondaryKeywords: string[];
  searchIntent: SeoSearchIntent;
  market: SeoMarket;
  title: string;
  metaDescription: string;
  h1: string;
  introduction: string;
  sections: SeoContentSection[];
  evidence: SeoEvidence[];
  ctaLabel: string;
  ctaHref: string;
}

export type SeoQualityIssueCode =
  | "invalid_slug"
  | "duplicate_slug"
  | "invalid_market"
  | "invalid_metadata"
  | "keyword_missing_from_heading"
  | "thin_introduction"
  | "insufficient_sections"
  | "thin_section"
  | "thin_content"
  | "missing_first_party_value"
  | "missing_local_evidence"
  | "invalid_evidence"
  | "invalid_cta"
  | "keyword_cannibalization"
  | "duplicate_title"
  | "near_duplicate_content";

export interface SeoQualityIssue {
  code: SeoQualityIssueCode;
  message: string;
  blocking: true;
  comparedSlug?: string;
}

export interface SeoQualityMetrics {
  wordCount: number;
  sectionCount: number;
  evidenceCount: number;
}

export interface SeoQualityResult {
  publishable: boolean;
  issues: SeoQualityIssue[];
  metrics: SeoQualityMetrics;
}
