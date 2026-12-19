import { describe, expect, it } from "vitest";
import { planSeoCandidates } from "./candidate-planner";
import type { SeoKeywordCandidate } from "./candidate-planner";

function candidate(overrides: Partial<SeoKeywordCandidate> = {}): SeoKeywordCandidate {
  return {
    keyword: "online friendship community",
    topic: "friendship",
    searchIntent: "community",
    market: { scope: "country", countryCode: "IN", locale: "en-IN" },
    monthlySearches: 500,
    source: "keyword_provider",
    ...overrides,
  };
}

describe("SEO candidate planner", () => {
  it("deduplicates equivalent keywords within the same market and intent", () => {
    const plan = planSeoCandidates([
      candidate(),
      candidate({ keyword: "Online Friendship Community!" }),
    ]);
    expect(plan.candidates).toHaveLength(1);
    expect(plan.rejected).toHaveLength(1);
    expect(plan.rejected[0]?.reason).toBe("Duplicate research candidate.");
  });

  it("keeps the same keyword when the market or intent is genuinely different", () => {
    const plan = planSeoCandidates([
      candidate(),
      candidate({ market: { scope: "country", countryCode: "PK", locale: "en-PK" } }),
    ]);
    expect(plan.candidates).toHaveLength(2);
  });

  it("excludes keywords already covered by an existing page", () => {
    const plan = planSeoCandidates(
      [candidate()],
      [{
        primaryKeyword: "online friendship community",
        searchIntent: "community",
        market: { scope: "country", countryCode: "IN", locale: "en-IN" },
      }],
    );
    expect(plan.candidates).toHaveLength(0);
    expect(plan.rejected[0]?.reason).toContain("existing page");
  });

  it("rejects city candidates without a city and country", () => {
    const plan = planSeoCandidates([
      candidate({ market: { scope: "city", locale: "en-IN" } }),
    ]);
    expect(plan.candidates).toHaveLength(0);
    expect(plan.rejected[0]?.reason).toContain("City candidates require");
  });

  it("caps the inventory at 2,000 candidates", () => {
    const input = Array.from({ length: 2_005 }, (_, index) =>
      candidate({ keyword: `friendship community topic ${index}` }),
    );
    const plan = planSeoCandidates(input, [], 5_000);
    expect(plan.requestedLimit).toBe(2_000);
    expect(plan.candidates).toHaveLength(2_000);
    expect(plan.rejected).toHaveLength(5);
  });
});
