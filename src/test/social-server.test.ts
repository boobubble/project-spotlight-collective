import { describe, expect, it, vi } from "vitest";
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Database } from "@/integrations/supabase/types";
import { executeSocialAction, loadSocialPage } from "@/lib/social/social.server";
import { pageInputSchema } from "@/lib/social/contracts";
import { catalogWriteSchema } from "@/lib/social/admin-catalog";
const id = "10000000-0000-4000-8000-000000000001";
const asClient = (value: unknown) => value as SupabaseClient<Database>;
describe("social service truth and authorization", () => {
  it("does not turn a missing friend-request service into an unrelated user directory", async () => {
    const rpc = vi
      .fn()
      .mockResolvedValue({ data: null, error: { code: "PGRST202", message: "missing" } });
    const from = vi.fn();
    const result = await loadSocialPage(
      asClient({ rpc, from }),
      id,
      pageInputSchema.parse({ section: "friend-requests" }),
    );
    expect(result.ready).toBe(false);
    expect(result.profiles).toEqual([]);
    expect(from).not.toHaveBeenCalled();
  });
  it("checks admin authority before invoking privileged changes", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: false, error: null });
    await expect(
      executeSocialAction(asClient({ rpc }), {
        action: "adjust-xp",
        targetUserId: id,
        amount: 5,
        reason: "Reward",
        requestId: id,
      }),
    ).rejects.toThrow("Administrator");
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith("current_user_has_role", { _role: "admin" });
  });
  const poem = {
    action: "create" as const,
    kind: "poem" as const,
    title: "Moon",
    body: "Quiet night",
    backgroundId: "love-rose-bokeh",
    requestId: id,
  };
  it("sends the chosen poetry background with the save", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { id, saved: true }, error: null });
    const result = await executeSocialAction(asClient({ rpc }), poem);
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc.mock.calls[0]?.[1]?._payload).toMatchObject({ backgroundId: "love-rose-bokeh" });
    expect(result).toMatchObject({ ok: true, backgroundSaved: true });
  });
  it("publishes without the background and says so when the database cannot store it yet", async () => {
    const rpc = vi
      .fn()
      .mockResolvedValueOnce({ data: null, error: { message: "invalid_payload", code: "P0001" } })
      .mockResolvedValueOnce({ data: { id, saved: true }, error: null });
    const result = await executeSocialAction(asClient({ rpc }), poem);
    expect(rpc).toHaveBeenCalledTimes(2);
    expect(rpc.mock.calls[1]?.[1]?._payload).not.toHaveProperty("backgroundId");
    expect(result).toMatchObject({ ok: true, backgroundSaved: false });
  });
  it("does not retry a rejected invalid background", async () => {
    const rpc = vi
      .fn()
      .mockResolvedValue({ data: null, error: { message: "invalid_poetry_background" } });
    await expect(executeSocialAction(asClient({ rpc }), poem)).rejects.toThrow(
      "could not be saved",
    );
    expect(rpc).toHaveBeenCalledTimes(1);
  });
  it("does not acknowledge malformed persisted results", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { saved: false, id }, error: null });
    await expect(
      executeSocialAction(asClient({ rpc }), { action: "like", id, requestId: id }),
    ).rejects.toThrow();
  });
  it("does not treat a permission error as missing infrastructure", async () => {
    const rpc = vi
      .fn()
      .mockResolvedValue({ data: null, error: { code: "42501", message: "denied" } });
    await expect(
      loadSocialPage(asClient({ rpc }), id, pageInputSchema.parse({ section: "feed" })),
    ).rejects.toThrow("could not be loaded");
  });
  it("requires a known version when editing administrative content", () => {
    expect(
      catalogWriteSchema.safeParse({
        section: "blog",
        id,
        name: "Post",
        value: "Text",
        enabled: true,
        expectedVersion: 0,
        requestId: id,
      }).success,
    ).toBe(false);
  });
  it("does not accept credential records in the administrative catalog", () => {
    expect(
      catalogWriteSchema.safeParse({
        section: "branding",
        name: "Service role secret",
        value: "not-a-secret",
        enabled: false,
        expectedVersion: 0,
        requestId: id,
      }).success,
    ).toBe(false);
  });
});
