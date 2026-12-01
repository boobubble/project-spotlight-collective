import { useCallback, useEffect, useRef, useState } from "react";
import { useServerFn } from "@tanstack/react-start";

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
  type ChatConversation,
  type ChatMe,
  type ChatMessage,
  type ChatPresence,
  type ChatRoom,
} from "@/lib/chat/chat.functions";
import { mergeMessages, nextPollDelay } from "@/lib/chat/merge-messages";

export type ChatTarget = { roomId: string | null; conversationId: string | null; title: string };
export type UiMessage = ChatMessage & { state?: "pending" | "failed" };

export function useYaarzoChat() {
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

  const [me, setMe] = useState<ChatMe>({ kind: "none" });
  const [meLoaded, setMeLoaded] = useState(false);
  const [rooms, setRooms] = useState<ChatRoom[]>([]);
  const [conversations, setConversations] = useState<ChatConversation[]>([]);
  const [target, setTarget] = useState<ChatTarget | null>(null);
  const [messages, setMessages] = useState<UiMessage[]>([]);
  const [presence, setPresence] = useState<ChatPresence[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [connection, setConnection] = useState<"idle" | "live" | "retrying">("idle");
  const lastSeq = useRef<number | null>(null);
  const lastRead = useRef(0);

  const refreshMe = useCallback(async () => {
    const next = await fetchMe();
    setMe(next);
    setMeLoaded(true);
    const r = await fetchRooms();
    if (r.ok) setRooms(r.data);
    const c = await fetchConvs();
    if (c.ok) setConversations(c.data);
    return next;
  }, [fetchMe, fetchRooms, fetchConvs]);

  useEffect(() => {
    void refreshMe();
    const { data } = supabase.auth.onAuthStateChange((event) => {
      if (event === "SIGNED_IN" || event === "SIGNED_OUT" || event === "USER_UPDATED") void refreshMe();
    });
    return () => data.subscription.unsubscribe();
  }, [refreshMe]);

  // Open the lobby by default once rooms are known.
  useEffect(() => {
    if (target || !rooms.length) return;
    const lobby = rooms.find((r) => r.isLobby) ?? rooms[0]!;
    setTarget({ roomId: lobby.id, conversationId: null, title: lobby.name });
  }, [rooms, target]);

  // Message polling for the active room or DM; cancelled on switch.
  useEffect(() => {
    setMessages([]);
    lastSeq.current = null;
    lastRead.current = 0;
    if (!target || me.kind === "none") return;
    if (target.conversationId && me.kind !== "user") return;
    let cancelled = false;
    let failures = 0;
    let timer: ReturnType<typeof setTimeout> | undefined;
    const t = { roomId: target.roomId, conversationId: target.conversationId };
    const tick = async () => {
      const r = await fetchMessages({ data: { target: t, afterSeq: lastSeq.current, beforeSeq: null } }).catch(() => null);
      if (cancelled) return;
      if (r?.ok) {
        failures = 0;
        setError(null);
        setConnection("live");
        if (r.data.length) {
          lastSeq.current = r.data[r.data.length - 1]!.seq;
          setMessages((cur) => mergeMessages(cur, r.data));
          if (me.kind === "user" && lastSeq.current > lastRead.current) {
            lastRead.current = lastSeq.current;
            void markRead({ data: { target: t, seq: lastSeq.current } }).catch(() => undefined);
          }
        }
      } else {
        failures += 1;
        setConnection("retrying");
        if (r && !r.ok) setError(r.error);
      }
      timer = setTimeout(tick, nextPollDelay(document.visibilityState === "visible", failures));
    };
    const onVisible = () => {
      if (document.visibilityState === "visible") {
        clearTimeout(timer);
        void tick();
      }
    };
    void tick();
    document.addEventListener("visibilitychange", onVisible);
    return () => {
      cancelled = true;
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", onVisible);
    };
  }, [target, me.kind, fetchMessages, markRead]);

  // Presence heartbeat for the active room.
  useEffect(() => {
    setPresence([]);
    const roomId = target?.roomId;
    if (!roomId || me.kind === "none") return;
    let cancelled = false;
    const run = async () => {
      const r = await beat({ data: { roomId } }).catch(() => null);
      if (!cancelled && r?.ok) setPresence(r.data);
    };
    void run();
    const id = setInterval(run, 25000);
    return () => {
      cancelled = true;
      clearInterval(id);
    };
  }, [target?.roomId, me.kind, beat]);

  const sendMessage = useCallback(
    async (body: string, retryOf?: UiMessage) => {
      if (!target || me.kind === "none") return;
      const clientMessageId = retryOf?.clientMessageId ?? crypto.randomUUID();
      const optimistic: UiMessage = retryOf
        ? { ...retryOf, state: "pending" }
        : {
            id: `local-${clientMessageId}`, seq: Number.MAX_SAFE_INTEGER, senderUserId: me.kind === "user" ? me.id : null,
            senderGuestId: me.kind === "guest" ? me.id : null, senderName: me.name, senderAvatarUrl: null, body,
            kind: "text", replyToId: null, createdAt: new Date().toISOString(), editedAt: null, deletedAt: null,
            clientMessageId, reactions: [], state: "pending",
          };
      setMessages((cur) => mergeMessages(cur, [optimistic]));
      const r = await send({
        data: { target: { roomId: target.roomId, conversationId: target.conversationId }, clientMessageId, body: optimistic.body ?? "", replyToId: null },
      }).catch(() => null);
      if (r?.ok) {
        setMessages((cur) => mergeMessages(cur, [r.data]));
        setError(null);
      } else {
        setMessages((cur) => cur.map((m) => (m.clientMessageId === clientMessageId ? { ...m, state: "failed" } : m)));
        setError(r && !r.ok ? r.error : "Message not sent. Check your connection.");
      }
    },
    [target, me, send],
  );

  const toggleReaction = useCallback(
    async (messageId: string, emoji: string) => {
      const r = await react({ data: { messageId, emoji } });
      if (!r.ok) return setError(r.error);
      setMessages((cur) =>
        cur.map((m) => {
          if (m.id !== messageId) return m;
          const existing = m.reactions.find((x) => x.emoji === emoji);
          const reactions = existing
            ? m.reactions
                .map((x) => (x.emoji === emoji ? { ...x, mine: r.data, count: x.count + (r.data ? 1 : -1) } : x))
                .filter((x) => x.count > 0)
            : [...m.reactions, { emoji, count: 1, mine: true }];
          return { ...m, reactions };
        }),
      );
    },
    [react],
  );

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
    if (me.kind === "guest") await leave();
    else await supabase.auth.signOut();
    setTarget(null);
    await refreshMe();
  }, [me.kind, leave, refreshMe]);

  return {
    me, meLoaded, rooms, conversations, target, setTarget, messages, presence, error, setError, connection,
    sendMessage, toggleReaction, joinAsGuest, signOut, refreshMe,
  };
}

export type YaarzoChatState = ReturnType<typeof useYaarzoChat>;
