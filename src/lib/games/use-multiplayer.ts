import { useCallback, useEffect, useRef, useState } from "react";
import type { Socket } from "socket.io-client";
import { supabase } from "@/integrations/supabase/client";
import { roomSchema, replySchema, type GameRoom, type GameReply } from "./contracts";
export function useMultiplayer(id: string | null | undefined, revision: number, resumeId?: string) {
  const socket = useRef<Socket | null>(null);
  const generation = useRef(0);
  const rememberedRoom = useRef<string | undefined>(undefined);
  const [state, setState] = useState<{
    revision: number;
    room: GameRoom | null;
    status: string;
    error: string;
  }>({ revision, room: null, status: "unavailable", error: "" });
  const current =
    state.revision === revision ? state : { revision, room: null, status: "connecting", error: "" };
  const accept = useCallback((value: unknown) => {
    const parsed = roomSchema.safeParse(value);
    if (parsed.success)
      setState((old) => ({
        ...old,
        room:
          old.room?.id === parsed.data.id && old.room.version > parsed.data.version
            ? old.room
            : parsed.data,
      }));
  }, []);
  useEffect(() => {
    const epoch = ++generation.current;
    let live = true;
    const url = import.meta.env["VITE_YAARZO_MULTIPLAYER_URL"] as string | undefined;
    setState({ revision, room: null, status: url && id ? "connecting" : "unavailable", error: "" });
    if (!url || !id) return;
    void (async () => {
      const { io } = await import("socket.io-client");
      if (!live) return;
      const s = io(url, {
        autoConnect: false,
        auth: (done) => {
          void supabase.auth
            .getSession()
            .then(({ data }) => done({ token: data.session?.access_token ?? "" }));
        },
      });
      socket.current = s;
      s.on("connect", () => {
        if (!live) return;
        setState((old) => ({ ...old, status: "connected", error: "" }));
        const roomId = rememberedRoom.current ?? resumeId;
        if (roomId)
          s.emit("resume", roomId, (reply: { ok: boolean; room?: unknown; error?: string }) => {
            if (live && epoch === generation.current) {
              if (reply.ok) accept(reply.room);
              else setState((old) => ({ ...old, error: reply.error ?? "Room unavailable" }));
            }
          });
      });
      s.on("room", (room: unknown) => {
        if (live) accept(room);
      });
      s.on("room_error", (error: string) => {
        if (live) setState((old) => ({ ...old, error, room: null, status: "unavailable" }));
      });
      s.on("disconnect", () => {
        if (live) setState((old) => ({ ...old, status: "reconnecting" }));
      });
      s.on("connect_error", () => {
        if (live)
          setState((old) => ({
            ...old,
            status: "unavailable",
            error: "Multiplayer service could not be reached. Your Yaarzo account is unchanged.",
          }));
      });
      s.connect();
    })().catch(() => {
      if (live)
        setState((old) => ({ ...old, status: "unavailable", error: "Multiplayer unavailable" }));
    });
    return () => {
      live = false;
      generation.current = epoch + 1;
      rememberedRoom.current = undefined;
      socket.current?.disconnect();
      socket.current = null;
    };
  }, [id, revision, accept, resumeId]);
  const send = useCallback(
    async (event: string, input: unknown) => {
      const s = socket.current;
      const epoch = generation.current;
      if (!s?.connected) throw Error("Multiplayer service unavailable");
      const reply = await new Promise<GameReply>((resolve, reject) =>
        s.timeout(8000).emit(event, input, (error: Error | null, response: unknown) => {
          if (error) {
            reject(Error("No acknowledgment; reconnect and retry the same request"));
            return;
          }
          const parsed = replySchema.safeParse(response);
          if (parsed.success) resolve(parsed.data);
          else reject(Error("Invalid multiplayer response"));
        }),
      );
      if (epoch !== generation.current || s !== socket.current) throw Error("Account changed");
      if (!reply.ok) throw Error(reply.error ?? "Game update failed");
      if (reply.room) {
        const parsed = roomSchema.parse(reply.room);
        rememberedRoom.current = parsed.id;
        accept(parsed);
      }
      return reply;
    },
    [accept],
  );
  return { ...current, send };
}
