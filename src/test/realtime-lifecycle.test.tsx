import { act, cleanup, renderHook } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const mock = vi.hoisted(() => ({
  revision: 0,
  me: vi.fn(),
  session: vi.fn(),
  messages: vi.fn(),
  channel: vi.fn(),
  removeChannel: vi.fn(),
  setAuth: vi.fn(),
}));
vi.mock("@tanstack/react-start", () => ({ useServerFn: (fn: unknown) => fn }));
vi.mock("@/components/chat/auth-state", () => ({
  useChatAuthState: () => ({ revision: mock.revision }),
}));
vi.mock("@/integrations/supabase/client", () => ({
  supabase: {
    auth: { getSession: mock.session },
    realtime: { setAuth: mock.setAuth },
    channel: mock.channel,
    removeChannel: mock.removeChannel,
  },
}));
vi.mock("@/lib/chat/chat.functions", () => ({
  getChatMe: mock.me,
  listChatMessages: mock.messages,
  listChatRooms: async () => ({ ok: true, data: [] }),
  listChatConversations: async () => ({ ok: true, data: [] }),
  getChatUserSettings: async () => ({ blockedIds: [] }),
  getChatPermissions: async () => ({ canModerate: false }),
  getChatReceipts: async () => [],
  chatHeartbeat: vi.fn(),
  guestJoin: vi.fn(),
  guestLeave: vi.fn(),
  markChatRead: vi.fn(),
  sendChatMessage: vi.fn(),
  toggleChatReaction: vi.fn(),
}));
import { useYaarzoChat } from "@/hooks/use-yaarzo-chat";

type Channel = {
  topic: string;
  status?: (status: string) => void;
  on: ReturnType<typeof vi.fn>;
  subscribe: ReturnType<typeof vi.fn>;
};
const channels: Channel[] = [];
beforeEach(() => {
  vi.useFakeTimers();
  mock.revision = 0;
  channels.length = 0;
  mock.me.mockResolvedValue({ kind: "user", id: "verified-user", name: "User" });
  mock.session.mockResolvedValue({
    data: { session: { user: { id: "verified-user" }, access_token: "test-only-token" } },
  });
  mock.messages.mockResolvedValue({ ok: true, data: [] });
  mock.setAuth.mockResolvedValue(undefined);
  mock.removeChannel.mockResolvedValue(undefined);
  mock.channel.mockImplementation((topic: string) => {
    const channel: Channel = { topic, on: vi.fn(), subscribe: vi.fn() };
    channel.on.mockReturnValue(channel);
    channel.subscribe.mockImplementation((status?: (value: string) => void) => {
      if (status) channel.status = status;
      return channel;
    });
    channels.push(channel);
    return channel;
  });
});
afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.resetAllMocks();
});
async function chooseDm(
  hook: ReturnType<typeof renderHook<ReturnType<typeof useYaarzoChat>, unknown>>,
) {
  await act(async () => {});
  await act(async () => {
    hook.result.current.setTarget({ roomId: null, conversationId: "dm-id", title: "DM" });
  });
}
describe("private Realtime lifecycle", () => {
  it("keeps polling after a disconnect, refreshes on reconnect and removes both channels", async () => {
    const hook = renderHook(() => useYaarzoChat());
    await chooseDm(hook);
    expect(channels.map((channel) => channel.topic)).toEqual(["dm:dm-id", "user:verified-user"]);
    const room = channels[0];
    if (!room) throw new Error("Missing DM channel");
    await act(async () => {
      room.status?.("CHANNEL_ERROR");
    });
    expect(hook.result.current.realtime).toBe(false);
    const before = mock.messages.mock.calls.length;
    await act(async () => {
      await vi.advanceTimersByTimeAsync(2500);
    });
    expect(mock.messages.mock.calls.length).toBeGreaterThan(before);
    await act(async () => {
      room.status?.("SUBSCRIBED");
    });
    expect(hook.result.current.realtime).toBe(true);
    hook.unmount();
    expect(mock.removeChannel).toHaveBeenCalledTimes(2);
  });
  it("does not create a late channel when authentication completes after unmount", async () => {
    let finish: (() => void) | undefined;
    mock.setAuth.mockImplementationOnce(
      () =>
        new Promise<void>((resolve) => {
          finish = resolve;
        }),
    );
    const hook = renderHook(() => useYaarzoChat());
    await chooseDm(hook);
    expect(mock.setAuth).toHaveBeenCalledOnce();
    hook.unmount();
    await act(async () => {
      finish?.();
    });
    expect(mock.channel).not.toHaveBeenCalled();
  });
  it("never subscribes with a different account's browser session", async () => {
    mock.session.mockResolvedValue({
      data: { session: { user: { id: "different-user" }, access_token: "test-only-token" } },
    });
    const hook = renderHook(() => useYaarzoChat());
    await chooseDm(hook);
    expect(mock.setAuth).not.toHaveBeenCalled();
    expect(mock.channel).not.toHaveBeenCalled();
  });
});
