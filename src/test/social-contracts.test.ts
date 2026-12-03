import { describe, it, expect } from "vitest";
import {
  actionSchema,
  canPerformAction,
  canVote,
  isMissingContract,
  pageInputSchema,
  rankScore,
  safeInternalLink,
} from "@/lib/social/contracts";
import { createOperationFence } from "@/lib/chat/operation-fence";
import { nextScrollPosition } from "@/lib/chat/scroll-anchor";
const requestId = "10000000-0000-4000-8000-000000000001";
const targetUserId = "10000000-0000-4000-8000-000000000002";
describe("social integrity contracts", () => {
  it("rejects client-invented authority", () =>
    expect(
      actionSchema.safeParse({ action: "like", id: targetUserId, requestId, admin: true }).success,
    ).toBe(false));
  it("rejects fractional wallet credits", () =>
    expect(
      actionSchema.safeParse({
        action: "adjust-wallet",
        requestId,
        targetUserId,
        amount: 1.5,
        reason: "reviewed",
      }).success,
    ).toBe(false));
  it("requires a reason for wallet adjustments", () =>
    expect(
      actionSchema.safeParse({ action: "adjust-wallet", requestId, targetUserId, amount: 20 })
        .success,
    ).toBe(false));
  it("requires a user for wallet adjustments", () =>
    expect(
      actionSchema.safeParse({ action: "adjust-wallet", requestId, amount: 20, reason: "reviewed" })
        .success,
    ).toBe(false));
  it("does not grant ordinary users result or reward authority", () => {
    expect(canPerformAction("calculate-results", false)).toBe(false);
    expect(canPerformAction("adjust-xp", false)).toBe(false);
    expect(canPerformAction("adjust-wallet", true)).toBe(true);
  });
  it("rejects competition end times before their start", () =>
    expect(
      actionSchema.safeParse({
        action: "create",
        kind: "competition",
        body: "Entry",
        startsAt: "2026-12-02T10:00:00Z",
        endsAt: "2026-12-02T09:00:00Z",
        requestId,
      }).success,
    ).toBe(false));
  it("prevents repeat votes and voting after the closing time", () => {
    const end = "2026-12-02T12:00:00Z";
    expect(canVote(Date.parse("2026-12-02T11:00:00Z"), end, true)).toBe(false);
    expect(canVote(Date.parse(end), end, false)).toBe(false);
    expect(canVote(Date.parse("2026-12-02T11:00:00Z"), end, false)).toBe(true);
  });
  it("rejects external notification destinations", () => {
    expect(safeInternalLink("//evil.example")).toBeNull();
    expect(safeInternalLink("/\\evil.example")).toBeNull();
    expect(safeInternalLink("/social/feed")).toBe("/social/feed");
  });
  it("distinguishes missing services from permission failures", () => {
    expect(isMissingContract({ code: "PGRST202", message: "missing" })).toBe(true);
    expect(isMissingContract({ code: "42501", message: "denied" })).toBe(false);
  });
  it("rejects negative page offsets", () =>
    expect(pageInputSchema.safeParse({ section: "feed", page: -1 }).success).toBe(false));
  it("decays trending scores with age", () =>
    expect(rankScore(8, 2, 1)).toBeGreaterThan(rankScore(8, 2, 24)));
});
describe("asynchronous chat boundaries", () => {
  it("invalidates previous-account completions including repeated identities", () => {
    const fence = createOperationFence();
    const current = fence.capture();
    expect(current()).toBe(true);
    fence.invalidate();
    fence.invalidate();
    expect(current()).toBe(false);
  });
  it("preserves the reader's position when history is prepended", () =>
    expect(
      nextScrollPosition(
        { firstId: "b", lastId: "d", height: 1000, top: 200, nearBottom: false },
        { firstId: "a", lastId: "d", height: 1300, ownPending: false },
      ),
    ).toBe(500));
  it("does not jump to incoming messages while reading history", () =>
    expect(
      nextScrollPosition(
        { firstId: "a", lastId: "c", height: 1000, top: 200, nearBottom: false },
        { firstId: "a", lastId: "d", height: 1300, ownPending: false },
      ),
    ).toBeNull());
});

describe("coin transactions are disabled", () => {
  const requestId = "00000000-0000-4000-8000-000000000001";
  const user = "00000000-0000-4000-8000-000000000002";
  it("rejects coin adjustments but keeps XP adjustments", async () => {
    const { actionSchema } = await import("@/lib/social/contracts");
    const base = { targetUserId: user, amount: 10, reason: "Helpful", requestId };
    expect(actionSchema.safeParse({ action: "adjust-wallet", ...base }).success).toBe(false);
    expect(actionSchema.safeParse({ action: "adjust-xp", ...base }).success).toBe(true);
  });
  it("rejects coin rewards on competitions", async () => {
    const { actionSchema } = await import("@/lib/social/contracts");
    const c = {
      action: "create",
      kind: "competition",
      title: "Poem",
      body: "Write",
      startsAt: "2027-01-01T00:00:00.000Z",
      endsAt: "2027-01-02T00:00:00.000Z",
      requestId,
    };
    expect(actionSchema.safeParse({ ...c, reward: 50 }).success).toBe(false);
    expect(actionSchema.safeParse(c).success).toBe(true);
  });
});
