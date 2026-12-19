import type { SeoMarket, SeoSearchIntent } from "./types";

export const MAX_SEO_PAGE_TARGET = 2_000;

export interface SeoKeywordCandidate {
  keyword: string;
  topic: string;
  searchIntent: SeoSearchIntent;
  market: SeoMarket;
  monthlySearches?: number;
  difficulty?: number;
  source: "search_console" | "keyword_provider" | "first_party" | "manual";
}

export interface SeoPlannedCandidate extends SeoKeywordCandidate {
  normalizedKeyword: string;
  planningKey: string;
  status: "needs_brief";
}

export interface SeoCandidatePlan {
  candidates: SeoPlannedCandidate[];
  rejected: Array<{ keyword: string; reason: string }>;
  requestedLimit: number;
  selectedCount: number;
}

/** Normalize candidate identity without changing the original keyword shown to editors. */
export function normalizeSeoKeyword(value: string): string {
  return value
    .normalize("NFKC")
    .toLocaleLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim()
    .replace(/\s+/g, " ");
}

function marketKey(market: SeoMarket): string {
  return [
    market.scope,
    market.countryCode ?? "",
    market.cityName ? normalizeSeoKeyword(market.cityName) : "",
    market.locale.toLocaleLowerCase(),
  ].join(":");
}

function planningKey(candidate: SeoKeywordCandidate): string {
  return [
    normalizeSeoKeyword(candidate.keyword),
    candidate.searchIntent,
    marketKey(candidate.market),
  ].join("|");
}

/**
 * Deduplicates researched opportunities before briefs or pages are generated.
 * This planner deliberately does not synthesize keywords or create pages from
 * country/city permutations; it only accepts explicit research candidates.
 */
export function planSeoCandidates(
  input: readonly SeoKeywordCandidate[],
  existing: readonly {
    primaryKeyword: string;
    searchIntent: SeoSearchIntent;
    market: SeoMarket;
  }[] = [],
  requestedLimit = MAX_SEO_PAGE_TARGET,
): SeoCandidatePlan {
  const safeLimit = Number.isFinite(requestedLimit)
    ? Math.max(1, Math.min(MAX_SEO_PAGE_TARGET, Math.floor(requestedLimit)))
    : MAX_SEO_PAGE_TARGET;
  const rejected: SeoCandidatePlan["rejected"] = [];
  const seen = new Set<string>();
  const existingKeys = new Set(
    existing.map((page) =>
      planningKey({
        keyword: page.primaryKeyword,
        searchIntent: page.searchIntent,
        market: page.market,
        topic: "",
        source: "first_party",
      }),
    ),
  );

  const unique: SeoPlannedCandidate[] = [];
  for (const candidate of input) {
    const keyword = normalizeSeoKeyword(candidate.keyword);
    if (!keyword || keyword.split(" ").length < 2) {
      rejected.push({ keyword: candidate.keyword, reason: "Keyword is empty or too broad to plan safely." });
      continue;
    }
    if (!candidate.topic.trim() || !candidate.market.locale.trim()) {
      rejected.push({ keyword: candidate.keyword, reason: "Topic and locale are required." });
      continue;
    }
    if (candidate.market.scope === "city" && (!candidate.market.cityName?.trim() || !candidate.market.countryCode)) {
      rejected.push({ keyword: candidate.keyword, reason: "City candidates require a city name and country code." });
      continue;
    }
    if (candidate.market.scope === "country" && !candidate.market.countryCode) {
      rejected.push({ keyword: candidate.keyword, reason: "Country candidates require a country code." });
      continue;
    }

    const key = planningKey(candidate);
    if (existingKeys.has(key)) {
      rejected.push({ keyword: candidate.keyword, reason: "An existing page already targets this keyword, intent and market." });
      continue;
    }
    if (seen.has(key)) {
      rejected.push({ keyword: candidate.keyword, reason: "Duplicate research candidate." });
      continue;
    }
    seen.add(key);
    unique.push({
      ...candidate,
      normalizedKeyword: keyword,
      planningKey: key,
      status: "needs_brief",
    });
  }

  unique.sort((a, b) => {
    const volumeA = a.monthlySearches ?? -1;
    const volumeB = b.monthlySearches ?? -1;
    if (volumeA !== volumeB) return volumeB - volumeA;
    return a.normalizedKeyword.localeCompare(b.normalizedKeyword);
  });

  const candidates = unique.slice(0, safeLimit);
  for (const candidate of unique.slice(safeLimit)) {
    rejected.push({ keyword: candidate.keyword, reason: "Page inventory target limit reached." });
  }

  return {
    candidates,
    rejected,
    requestedLimit: safeLimit,
    selectedCount: candidates.length,
  };
}
