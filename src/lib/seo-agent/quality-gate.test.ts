import { describe, expect, it } from "vitest";
import { evaluateSeoDraft } from "./quality-gate";
import type { SeoPageDraft } from "./types";

function makeDraft(overrides: Partial<SeoPageDraft> = {}): SeoPageDraft {
  const paragraph =
    "Yaarzo gives members a practical way to discover interest-based conversations, join relevant communities, and build real connections. The experience includes public chatrooms, member profiles, community discussions and poetry activities. Visitors can explore the available community features and decide whether the platform fits the conversations they want to have. Members can browse available rooms, read community guidelines, and choose conversations that match their interests before creating an account.";
  return {
    slug: "online-friendship-community",
    primaryKeyword: "online friendship community",
    secondaryKeywords: ["make friends online", "community chat"],
    searchIntent: "community",
    market: { scope: "global", locale: "en" },
    title: "Online Friendship Community | Meet People on Yaarzo",
    metaDescription:
      "Explore an online friendship community on Yaarzo, discover interest-based conversations, and connect with people through shared communities.",
    h1: "Online Friendship Community for Real Conversations",
    introduction:
      "Yaarzo is an online friendship community built around real conversations and shared interests. Explore how chatrooms, member profiles and community spaces help people find relevant conversations.",
    sections: [
      { heading: "Explore interest-based conversations", body: paragraph },
      { heading: "Join community chatrooms", body: paragraph },
      { heading: "Take part in community activities", body: paragraph },
    ],
    evidence: [
      {
        kind: "product_feature",
        description:
          "Yaarzo includes public chatrooms and member profiles that let visitors discover active conversations and choose a community before joining.",
      },
    ],
    ctaLabel: "Explore Yaarzo",
    ctaHref: "/",
    ...overrides,
  };
}

describe("SEO Agent quality gate", () => {
  it("accepts a substantive draft with first-party value", () => {
    const result = evaluateSeoDraft(makeDraft());
    expect(result.publishable).toBe(true);
    expect(result.issues).toEqual([]);
    expect(result.metrics.sectionCount).toBe(3);
  });

  it("rejects thin content and missing first-party evidence", () => {
    const draft = makeDraft({
      introduction: "Short intro.",
      sections: [{ heading: "About", body: "Short body." }],
      evidence: [],
    });
    const result = evaluateSeoDraft(draft);
    expect(result.publishable).toBe(false);
    expect(result.issues.map((issue) => issue.code)).toEqual(
      expect.arrayContaining([
        "thin_introduction",
        "insufficient_sections",
        "thin_section",
        "thin_content",
        "missing_first_party_value",
      ]),
    );
  });

  it("rejects a city page without verified local context", () => {
    const draft = makeDraft({
      market: { scope: "city", countryCode: "IN", cityName: "Pune", locale: "en-IN" },
    });
    const result = evaluateSeoDraft(draft);
    expect(result.issues.map((issue) => issue.code)).toContain("missing_local_evidence");
  });

  it("rejects duplicate slugs", () => {
    const existing = makeDraft();
    const result = evaluateSeoDraft(makeDraft(), [existing]);
    expect(result.issues.map((issue) => issue.code)).toContain("duplicate_slug");
  });

  it("rejects keyword cannibalization and near-duplicate content", () => {
    const existing = makeDraft();
    const draft = makeDraft({ slug: "online-friendship-community-2" });
    const result = evaluateSeoDraft(draft, [existing]);
    expect(result.issues.map((issue) => issue.code)).toContain("keyword_cannibalization");
    expect(result.issues.map((issue) => issue.code)).toContain("near_duplicate_content");
  });

  it("rejects unsafe or invalid CTAs", () => {
    const result = evaluateSeoDraft(makeDraft({ ctaHref: "/admin/users" }));
    expect(result.issues.map((issue) => issue.code)).toContain("invalid_cta");
  });
});
