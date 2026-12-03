import { useCallback, useEffect, useRef, useState } from "react";
import { useServerFn } from "@tanstack/react-start";
import type { RealtimeChannel } from "@supabase/supabase-js";
import { supabase } from "@/integrations/supabase/client";
import {
  chatHeartbeat,
  getChatMe,
  guestJoin,
  guestLeave,
  listChatConversations,
  listChatMessages,
  listChatRooms,
  markChatRead,
  sendChatMessage,
  toggleChatReaction,
  getChatPermissions,
  getChatReceipts,
  getChatUserSettings,
  type ChatConversation,
  type ChatMe,
  type ChatMessage,
  type ChatPresence,
  type ChatRoom,
} from "@/lib/chat/chat.functions";
import { mergeMessages, nextPollDelay } from "@/lib/chat/merge-messages";
import { isChatDoorbell } from "@/lib/chat/realtime-events";
import { useChatAuthState } from "@/components/chat/auth-state";
import type { UploadedAttachment } from "@/lib/chat/attachments";
import { readLoadedHistory } from "@/lib/chat/sync-history";
import { useOperationFence } from "@/lib/chat/operation-fence";

export type ChatTarget = { roomId: string | null; conversationId: string | null; title: string };
export type UiMessage = ChatMessage & { state?: "pending" | "failed" };

export function useYaarzoChat() {
  const { revision } = useChatAuthState();
  const fetchMe = useServerFn(getChatMe);
  const fetchRooms = useServerFn(listChatRooms);
  const fetchConvs = useServerFn(listChatConversations);
  const fetchMessages = useServerFn(listChatMessages);
  const send = useServerFn(sendChatMessage);
  const beat = useServerFn(chatHeartbeat);
  const join = useServerFn(guestJoin);
  const leave = useServerFn(guestLeave);
  const react = useServerFn(toggleChatReaction);
  const markRead = useServerFn(markChatRead);
  const permissions = useServerFn(getChatPermissions);
  const fetchReceipts = useServerFn(getChatReceipts);
  const fetchUserSettings = useServerFn(getChatUserSettings);
  const [me, setMe] = useState<ChatMe>({ kind: "none" });
  const userId = me.kind === "user" ? me.id : null;
  const [meLoaded, setMeLoaded] = useState(false);
  const [rooms, setRooms] = useState<ChatRoom[]>([]);
  const [conversations, setConversations] = useState<ChatConversation[]>([]);
  const [target, setTarget] = useState<ChatTarget | null>(null);
  const [messages, setMessages] = useState<UiMessage[]>([]);
  const messagesRef = useRef(messages);
  messagesRef.current = messages;
  const [presence, setPresence] = useState<ChatPresence[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [pollError, setPollError] = useState<string | null>(null);
  const [blockedIds, setBlockedIds] = useState<string[]>([]);
  const [connection, setConnection] = useState<"idle" | "live" | "retrying">("idle");
  const [realtime, setRealtime] = useState(false);
  const [typing, setTyping] = useState(false);
  const [canModerate, setCanModerate] = useState(false);
  const [canSend, setCanSend] = useState(false);
  const [hasOlder, setHasOlder] = useState(false);
  const [loadingOlder, setLoadingOlder] = useState(false);
  const [reply, setReply] = useState<ChatMessage | null>(null);
  const [receipts, setReceipts] = useState<{ user_id: string; last_read_seq: number }[]>([]);
  const channelRef = useRef<RealtimeChannel | null>(null);
  const wakeRef = useRef<() => void>(() => undefined);
  const fullRefreshRef = useRef(false);
  const typingUntil = useRef(0);
  const lastTypingSent = useRef(0);
  const key = target
    ? `${revision}:${target.roomId ?? target.conversationId}:${me.kind === "none" ? "none" : me.id}`
    : "";
  const actionFence = useOperationFence(key);
  const activeKey = useRef(key);
  const identityRequest = useRef(0);
  const collectionRequest = useRef(0);
  activeKey.current = key;

  const refreshMe = useCallback(async () => {
    const request = ++identityRequest.current;
    activeKey.current = "";
    setMeLoaded(false);
    setMe({ kind: "none" });
    setTarget(null);
    setRooms([]);
    setConversations([]);
    setMessages([]);
    setPresence([]);
    setBlockedIds([]);
    setReply(null);
    setReceipts([]);
    setCanModerate(false);
    setLoadingOlder(false);
    setError(null);
    setPollError(null);
    try {
      const next = await fetchMe();
      if (request !== identityRequest.current) return next;
      if (next.kind === "user") {
        const settings = await fetchUserSettings();
        if (request !== identityRequest.current) return next;
        setBlockedIds(settings.blockedIds);
      } else setBlockedIds([]);
      const [r, c] = await Promise.all([fetchRooms(), fetchConvs()]);
      if (request !== identityRequest.current) return next;
      setMe(next);
      if (r.ok) setRooms(r.data);
      else setError(r.error);
      if (c.ok) setConversations(c.data);
      else setError(c.error);
      return next;
    } catch {
      if (request === identityRequest.current) {
        setMe({ kind: "none" });
        setConversations([]);
        setMessages([]);
        setTarget(null);
        setError("Yaarzo couldn't connect. Please try again.");
      }
      return { kind: "none" } as ChatMe;
    } finally {
      if (request === identityRequest.current) setMeLoaded(true);
    }
  }, [fetchMe, fetchRooms, fetchConvs, fetchUserSettings]);

  // Refresh membership/profile summaries without tearing down the selected room
  // or DM. Only a real identity transition belongs in refreshMe.
  const refreshChatData = useCallback(async () => {
    const identity = identityRequest.current;
    const request = ++collectionRequest.current;
    const current = me;
    try {
      const next = await fetchMe();
      if (identity !== identityRequest.current || request !== collectionRequest.current) return;
      if (
        next.kind !== current.kind ||
        (next.kind !== "none" && current.kind !== "none" && next.id !== current.id)
      ) {
        await refreshMe();
        return;
      }
      const [r, c, settings] = await Promise.all([
        fetchRooms(),
        fetchConvs(),
        next.kind === "user" ? fetchUserSettings() : null,
      ]);
      if (identity !== identityRequest.current || request !== collectionRequest.current) return;
      setMe(next);
      if (r.ok) setRooms(r.data);
      else setError(r.error);
      if (c.ok) setConversations(c.data);
      else setError(c.error);
      if (settings) setBlockedIds(settings.blockedIds);
    } catch {
      if (identity === identityRequest.current && request === collectionRequest.current)
        setError("Chat details couldn't be refreshed. Please try again.");
    }
  }, [me, fetchMe, fetchRooms, fetchConvs, fetchUserSettings, refreshMe]);

  useEffect(() => {
    void refreshMe();
  }, [refreshMe, revision]);

  useEffect(() => {
    if (target) return;
    const lobby = rooms.find((r) => r.isLobby) ?? rooms[0];
    if (lobby) setTarget({ roomId: lobby.id, conversationId: null, title: lobby.name });
  }, [rooms, target]);

  const refreshMessages = useCallback(() => {
    fullRefreshRef.current = true;
    wakeRef.current();
  }, []);

  useEffect(() => {
    setMessages([]);
    setReply(null);
    setReceipts([]);
    setError(null);
    setPollError(null);
    setConnection("idle");
    setHasOlder(false);
    if (!target || me.kind === "none" || (target.conversationId && me.kind !== "user")) return;
    const identity = identityRequest.current;
    let cancelled = false,
      inFlight = false,
      queued = false;
    let failures = 0,
      iteration = 0,
      lastSeq: number | null = null,
      lastRead = 0;
    let timer: ReturnType<typeof setTimeout> | undefined;
    const t = { roomId: target.roomId, conversationId: target.conversationId };
    const tick = async () => {
      if (cancelled || identity !== identityRequest.current) return;
      if (inFlight) {
        queued = true;
        return;
      }
      clearTimeout(timer);
      inFlight = true;
      const snapshot = fullRefreshRef.current || iteration % 4 === 0;
      fullRefreshRef.current = false;
      const oldestLoaded = messagesRef.current.find((message) => !message.state)?.seq ?? null;
      const r = snapshot
        ? await readLoadedHistory(async (beforeSeq) => {
            const page = await fetchMessages({ data: { target: t, afterSeq: null, beforeSeq } });
            if (!page.ok) throw new Error(page.error);
            return page.data;
          }, oldestLoaded)
            .then((data) => ({ ok: true as const, data }))
            .catch(() => null)
        : await fetchMessages({
            data: { target: t, afterSeq: lastSeq, beforeSeq: null },
          }).catch(() => null);
      if (cancelled || identity !== identityRequest.current) return;
      if (r?.ok) {
        failures = 0;
        setPollError(null);
        setConnection("live");
        if (lastSeq === null) setHasOlder(r.data.length === 50);
        const newest = r.data.at(-1);
        if (newest) lastSeq = Math.max(lastSeq ?? 0, newest.seq);
        // Snapshot refreshes edits/reactions too; poll cursor catches intervening inserts.
        setMessages((cur) => mergeMessages(cur, r.data));
        if (me.kind === "user") {
          if (lastSeq !== null && lastSeq > lastRead && document.visibilityState === "visible") {
            const marked = await markRead({ data: { target: t, seq: lastSeq } }).catch(() => null);
            if (marked?.ok) lastRead = lastSeq;
          }
          const read = await fetchReceipts({ data: { target: t } }).catch(() => []);
          if (!cancelled && identity === identityRequest.current) setReceipts(read);
        }
      } else {
        failures++;
        setConnection("retrying");
        if (r && !r.ok) setPollError(r.error);
      }
      iteration++;
      inFlight = false;
      if (cancelled) return;
      if (queued) {
        queued = false;
        void tick();
      } else
        timer = setTimeout(tick, nextPollDelay(document.visibilityState === "visible", failures));
    };
    wakeRef.current = () => void tick();
    const onVisible = () => {
      if (document.visibilityState === "visible") {
        fullRefreshRef.current = true;
        void tick();
      }
    };
    void tick();
    document.addEventListener("visibilitychange", onVisible);
    return () => {
      cancelled = true;
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", onVisible);
      wakeRef.current = () => undefined;
    };
  }, [key, target, me.kind, fetchMessages, markRead, fetchReceipts]);

  useEffect(() => {
    setPresence([]);
    setCanModerate(false);
    setCanSend(!target?.conversationId);
    const roomId = target?.roomId;
    if (me.kind === "none") return;
    const identity = identityRequest.current;
    let cancelled = false;
    if (me.kind === "user")
      void permissions({
        data: { roomId: roomId ?? null, conversationId: target?.conversationId ?? null },
      })
        .then((p) => {
          if (!cancelled && identity === identityRequest.current) {
            setCanModerate(p.canModerate);
            setCanSend(p.canSend === true);
          }
        })
        .catch(() => {
          if (!cancelled && identity === identityRequest.current) {
            setCanSend(false);
            setError("Chat permissions could not be checked. Please retry.");
          }
        });
    const run = async () => {
      if (!roomId) return;
      const r = await beat({ data: { roomId } }).catch(() => null);
      if (!cancelled && identity === identityRequest.current && r?.ok) setPresence(r.data);
    };
    void run();
    const id = setInterval(run, 25000);
    return () => {
      cancelled = true;
      clearInterval(id);
    };
  }, [key, target?.roomId, target?.conversationId, me.kind, beat, permissions]);

  // Private, authorized V5 topics. Guests deliberately never subscribe.
  useEffect(() => {
    setRealtime(false);
    setTyping(false);
    typingUntil.current = 0;
    if (!userId || !target) return;
    const identity = identityRequest.current;
    let cancelled = false;
    let channel: RealtimeChannel | null = null;
    let personal: RealtimeChannel | null = null;
    const topic = target.roomId ? `room:${target.roomId}` : `dm:${target.conversationId}`;
    const start = async () => {
      const { data } = await supabase.auth.getSession();
      if (
        cancelled ||
        identity !== identityRequest.current ||
        !data.session ||
        data.session.user.id !== userId
      )
        return;
      await supabase.realtime.setAuth(data.session.access_token);
      if (cancelled || identity !== identityRequest.current) return;
      channel = supabase.channel(topic, { config: { private: true, broadcast: { self: false } } });
      channel.on("broadcast", { event: "message" }, ({ payload }) => {
        if (
          !cancelled &&
          identity === identityRequest.current &&
          isChatDoorbell("message", payload)
        )
          refreshMessages();
      });
      channel.on("broadcast", { event: "reaction" }, ({ payload }) => {
        if (
          !cancelled &&
          identity === identityRequest.current &&
          isChatDoorbell("reaction", payload)
        )
          refreshMessages();
      });
      // Typing contains no identity, profile or content; it is only ephemeral indication.
      channel.on("broadcast", { event: "typing" }, ({ payload }) => {
        if (
          !cancelled &&
          identity === identityRequest.current &&
          payload &&
          payload.typing === true
        ) {
          typingUntil.current = Date.now() + 5000;
          setTyping(true);
        }
      });
      channel.subscribe((status) => {
        if (cancelled) return;
        const live = status === "SUBSCRIBED";
        setRealtime(live);
        if (live) refreshMessages();
      });
      channelRef.current = channel;
      personal = supabase.channel(`user:${userId}`, { config: { private: true } });
      personal
        .on("broadcast", { event: "dm_unread" }, ({ payload }) => {
          if (isChatDoorbell("dm_unread", payload))
            void fetchConvs()
              .then((r) => {
                if (!cancelled && identity === identityRequest.current && r.ok)
                  setConversations(r.data);
              })
              .catch(() => undefined);
        })
        .subscribe();
    };
    void start().catch(() => {
      if (!cancelled) setRealtime(false);
    });
    const typingTimer = setInterval(() => {
      if (Date.now() > typingUntil.current) setTyping(false);
    }, 500);
    return () => {
      cancelled = true;
      clearInterval(typingTimer);
      channelRef.current = null;
      if (channel) void supabase.removeChannel(channel);
      if (personal) void supabase.removeChannel(personal);
    };
  }, [key, target, userId, refreshMessages, fetchConvs]);

  // Poll DM summaries as a fallback if the personal doorbell cannot connect.
  useEffect(() => {
    if (!userId) return;
    const request = identityRequest.current;
    let cancelled = false;
    const id = setInterval(() => {
      void fetchConvs()
        .then((r) => {
          if (!cancelled && request === identityRequest.current && r.ok) setConversations(r.data);
        })
        .catch(() => undefined);
    }, 15000);
    return () => {
      cancelled = true;
      clearInterval(id);
    };
  }, [userId, fetchConvs]);

  const notifyTyping = useCallback(() => {
    if (!realtime || Date.now() - lastTypingSent.current < 1500) return;
    lastTypingSent.current = Date.now();
    void channelRef.current?.send({
      type: "broadcast",
      event: "typing",
      payload: { typing: true },
    });
  }, [realtime]);

  const sendMessage = useCallback(
    async (body: string, retryOf?: UiMessage, uploads: UploadedAttachment[] = []) => {
      if (!target || me.kind === "none") return;
      if (target.conversationId && !canSend) {
        setError("Messaging is unavailable in this conversation. You can still read its history.");
        return;
      }
      const requestKey = key;
      const current = actionFence.capture();
      const clientMessageId = retryOf?.clientMessageId ?? crypto.randomUUID();
      const optimistic: UiMessage = retryOf
        ? { ...retryOf, state: "pending" }
        : {
            id: `local-${clientMessageId}`,
            seq: Number.MAX_SAFE_INTEGER,
            senderUserId: me.kind === "user" ? me.id : null,
            senderGuestId: me.kind === "guest" ? me.id : null,
            senderName: me.name,
            senderAvatarUrl: null,
            body,
            kind: "text",
            replyToId: reply?.id ?? null,
            createdAt: new Date().toISOString(),
            editedAt: null,
            deletedAt: null,
            clientMessageId,
            reactions: [],
            attachments: uploads.map((file) => ({ id: file.path, ...file })),
            state: "pending",
          };
      setReply(null);
      setMessages((cur) => mergeMessages(cur, [optimistic]));
      const r = await send({
        data: {
          target: { roomId: target.roomId, conversationId: target.conversationId },
          clientMessageId,
          body: optimistic.body ?? "",
          replyToId: optimistic.replyToId,
          attachmentPaths: (optimistic.attachments ?? []).map((file) => file.path),
        },
      }).catch(() => null);
      if (!current() || activeKey.current !== requestKey) return;
      if (r?.ok) {
        setMessages((cur) => mergeMessages(cur, [r.data]));
        setError(null);
        refreshMessages();
      } else {
        setMessages((cur) =>
          cur.map((m) => (m.clientMessageId === clientMessageId ? { ...m, state: "failed" } : m)),
        );
        setError(r && !r.ok ? r.error : "Message not sent. Check your connection.");
      }
    },
    [target, me, key, reply, send, refreshMessages, canSend, actionFence],
  );

  const toggleReaction = useCallback(
    async (messageId: string, emoji: string) => {
      const current = actionFence.capture();
      let r;
      try {
        r = await react({ data: { messageId, emoji } });
      } catch {
        if (current()) setError("The reaction could not be saved. Please retry.");
        return;
      }
      if (!current()) return;
      if (!r.ok) return setError(r.error);
      refreshMessages();
    },
    [react, refreshMessages, actionFence],
  );

  const loadOlder = useCallback(async () => {
    if (!target || loadingOlder) return;
    const oldest = messages.find((m) => !m.state);
    if (!oldest) return;
    setLoadingOlder(true);
    const requestKey = key;
    const current = actionFence.capture();
    try {
      const r = await fetchMessages({
        data: {
          target: { roomId: target.roomId, conversationId: target.conversationId },
          afterSeq: null,
          beforeSeq: oldest.seq,
        },
      });
      if (!current() || activeKey.current !== requestKey) return;
      if (r.ok) {
        setMessages((cur) => mergeMessages(cur, r.data));
        setHasOlder(r.data.length === 50);
      } else setError(r.error);
    } catch {
      if (current() && activeKey.current === requestKey)
        setError("Older messages are unavailable. Please try again.");
    } finally {
      if (current() && activeKey.current === requestKey) setLoadingOlder(false);
    }
  }, [target, messages, key, loadingOlder, fetchMessages, actionFence]);

  const joinAsGuest = useCallback(
    async (nickname: string, gender: "male" | "female" | "other") => {
      const r = await join({ data: { nickname, gender } });
      if (!r.ok) return r.error;
      await refreshMe();
      return null;
    },
    [join, refreshMe],
  );

  const signOut = useCallback(async () => {
    try {
      if (me.kind === "guest") {
        const result = await leave();
        if (result?.ok === false) {
          setError("Sign-out failed. Please retry.");
          return;
        }
      } else {
        const { error: logoutError } = await supabase.auth.signOut();
        if (logoutError) {
          setError("Sign-out failed. Please retry.");
          return;
        }
      }
      setTarget(null);
      await refreshMe();
    } catch {
      setError("Sign-out failed. Please retry.");
    }
  }, [me.kind, leave, refreshMe]);

  return {
    me,
    meLoaded,
    rooms,
    conversations,
    target,
    setTarget,
    messages: messages.filter((m) => !m.senderUserId || !blockedIds.includes(m.senderUserId)),
    presence,
    error: error ?? pollError,
    setError,
    connection,
    sendMessage,
    toggleReaction,
    joinAsGuest,
    signOut,
    refreshMe,
    refreshChatData,
    refreshMessages,
    realtime,
    typing,
    notifyTyping,
    canModerate,
    canSend,
    reply,
    setReply,
    hasOlder,
    loadingOlder,
    loadOlder,
    receipts,
  };
}
export type YaarzoChatState = ReturnType<typeof useYaarzoChat>;
