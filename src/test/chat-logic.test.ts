import { describe, expect, it } from "vitest";

import { chatErrorMessage } from "@/lib/chat/chat-errors";
import { mergeMessages, nextPollDelay } from "@/lib/chat/merge-messages";

const m = (id: string, seq: number, clientMessageId: string) => ({ id, seq, clientMessageId });

describe("chat message merging", () => {
  it("replaces the pending copy with the server copy instead of duplicating it", () => {
    const merged = mergeMessages([m("local-a", Number.MAX_SAFE_INTEGER, "a")], [m("srv-1", 10, "a")]);
    expect(merged.map((x) => x.id)).toEqual(["srv-1"]);
  });

  it("ignores a message delivered twice by polling", () => {
    const once = mergeMessages([], [m("srv-1", 1, "a"), m("srv-2", 2, "b")]);
    expect(mergeMessages(once, [m("srv-2", 2, "b")])).toHaveLength(2);
  });

  it("keeps messages in send order", () => {
    expect(mergeMessages([m("x", 5, "x")], [m("y", 3, "y")]).map((x) => x.seq)).toEqual([3, 5]);
  });
});

describe("polling cadence", () => {
  it("polls every 2.5 s while visible and 15 s while hidden", () => {
    expect(nextPollDelay(true, 0)).toBe(2500);
    expect(nextPollDelay(false, 0)).toBe(15000);
  });

  it("backs off after failures, capped at 30 s", () => {
    expect(nextPollDelay(true, 1)).toBe(5000);
    expect(nextPollDelay(true, 10)).toBe(30000);
  });
});

describe("chat error messages", () => {
  it("explains rate limits and hides raw database text", () => {
    expect(chatErrorMessage("rate_limited")).toMatch(/too fast|bit fast/);
    expect(chatErrorMessage("some internal sql error")).toBe("Something went wrong. Please try again.");
  });
});
