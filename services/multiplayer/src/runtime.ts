import { randomUUID } from "node:crypto";
import { Server } from "socket.io";
import type { Server as HttpServer } from "node:http";
import { z } from "zod";
import { commandSchema, gameTypes } from "../../../src/lib/games/contracts";
import {
  act,
  createInvite,
  createRoom,
  joinRoom,
  member,
  start,
  view,
  type Player,
  type Room,
} from "./core";
export type Store = {
  load(id: string): Promise<Room>;
  create(room: Room): Promise<void>;
  commit(
    room: Room,
    version: number,
    actor: string,
    request: string,
    transport: string,
  ): Promise<Room>;
  receipt(room: string, actor: string, request: string): Promise<Room | undefined>;
  list(): Promise<Room[]>;
  claim(actor: string, transport: string): Promise<void>;
  current(actor: string, transport: string): Promise<boolean>;
};
export type Identity = {
  verify(token: string): Promise<Player>;
  friends(actor: string, target: string): Promise<boolean>;
};
export function multiplayer(
  server: HttpServer,
  store: Store,
  identity: Identity,
  origins: string[],
) {
  const io = new Server(server, {
    cors: { origin: origins, credentials: false },
    allowRequest: (req, done) =>
      done(null, !!req.headers.origin && origins.includes(req.headers.origin)),
    maxHttpBufferSize: 16384,
  });
  io.use(async (socket, next) => {
    try {
      const token = z.string().min(1).max(8192).parse(socket.handshake.auth["token"]);
      const player = await identity.verify(token);
      const transport = randomUUID();
      await store.claim(player.id, transport);
      socket.data = { player, token, transport };
      next();
    } catch {
      next(Error("Sign in to Yaarzo to play"));
    }
  });
  io.on("connection", (socket) => {
    let selected: string | null = null;
    let reading = false;
    let selectionRevision = 0;
    const select = (roomId: string, revision: number) => {
      if (revision !== selectionRevision) return;
      selected = roomId;
      socket.data["room"] = roomId;
    };
    const authorize = async () => {
      const p = await identity.verify(socket.data["token"]);
      if (
        p.id !== socket.data["player"].id ||
        !(await store.current(p.id, socket.data["transport"]))
      )
        throw Error("Session replaced; reconnect");
      return p;
    };
    const publish = async (room: Room) => {
      for (const peer of io.sockets.sockets.values()) {
        if (peer.data["room"] === room.id) {
          try {
            const recipient = await identity.verify(peer.data["token"]);
            if (
              recipient.id === peer.data["player"].id &&
              (await store.current(recipient.id, peer.data["transport"]))
            ) {
              if (peer.data["room"] === room.id) peer.emit("room", view(room, recipient.id));
            } else peer.disconnect(true);
          } catch {
            peer.emit("room_error", "Room unavailable");
          }
        }
      }
    };
    socket.on("list", async (_input, ack) => {
      if (typeof ack !== "function") return;
      try {
        await authorize();
        ack({
          ok: true,
          rooms: (await store.list()).map((r) => ({
            id: r.id,
            gameType: r.gameType,
            players: r.players.length,
            maxPlayers: r.maxPlayers,
          })),
        });
      } catch {
        ack({ ok: false, error: "Game rooms unavailable" });
      }
    });
    socket.on("create", async (input, ack) => {
      if (typeof ack !== "function") return;
      const operation = ++selectionRevision;
      try {
        const p = await authorize();
        const d = z
          .object({
            gameType: z.enum(gameTypes),
            private: z.boolean(),
            maxPlayers: z.number().int(),
          })
          .parse(input);
        const r = createRoom(p, d.gameType, d.private, d.maxPlayers);
        await store.create(r);
        await authorize();
        select(r.id, operation);
        ack({ ok: true, room: view(r, p.id) });
      } catch (e) {
        ack({ ok: false, error: e instanceof Error ? e.message : "Create failed" });
      }
    });
    socket.on("resume", async (input, ack) => {
      if (typeof ack !== "function") return;
      const operation = ++selectionRevision;
      try {
        const p = await authorize();
        const id = z.string().uuid().parse(input);
        const r = await store.load(id);
        member(r, p.id);
        await authorize();
        select(id, operation);
        ack({ ok: true, room: view(r, p.id) });
      } catch {
        ack({ ok: false, error: "Room unavailable" });
      }
    });
    socket.on("command", async (input, ack) => {
      if (typeof ack !== "function") return;
      const operation = ++selectionRevision;
      try {
        const p = await authorize();
        const d = commandSchema.parse(input);
        if (Buffer.byteLength(JSON.stringify(d.payload)) > 8192) throw Error("Action too large");
        const prior = await store.receipt(d.roomId, p.id, d.requestId);
        if (prior) {
          member(prior, p.id);
          const current = await store.load(d.roomId);
          await authorize();
          select(current.id, operation);
          ack({ ok: true, room: view(current, p.id) });
          return;
        }
        const r = structuredClone(await store.load(d.roomId));
        if (d.type !== "JOIN" && r.version !== d.version)
          throw Error("Room changed; refresh and retry");
        const expected = r.version;
        let token: string | undefined;
        if (d.type === "JOIN") joinRoom(r, p, d.token);
        else {
          member(r, p.id);
          if (d.type === "READY") {
            if (r.status !== "LOBBY") throw Error("Match already started");
            member(r, p.id).ready = d.ready ?? true;
          } else if (d.type === "START") {
            if (d.bots) throw Error("Automated players are not available on this service");
            start(r, p.id, 0);
          } else if (d.type === "INVITE") {
            if (!d.target || !(await identity.friends(p.id, d.target)))
              throw Error("Invite a current Yaarzo friend");
            token = createInvite(r, p.id, d.target);
          } else if (d.type === "ACTION") act(r, p.id, d.action ?? "", d.payload);
        }
        if (!(await store.current(p.id, socket.data["transport"])))
          throw Error("Session replaced; reconnect");
        const saved = await store.commit(r, expected, p.id, d.requestId, socket.data["transport"]);
        select(r.id, operation);
        ack({ ok: true, room: view(saved, p.id), ...(token ? { token } : {}) });
        await publish(saved);
      } catch (e) {
        ack({ ok: false, error: e instanceof Error ? e.message : "Game update failed" });
      }
    });
    // Database is authority across instances and restarts; no in-memory room ownership.
    const timer = setInterval(async () => {
      if (!selected || reading) return;
      reading = true;
      const roomId = selected;
      const selection = selectionRevision;
      try {
        const p = await authorize();
        const r = await store.load(roomId);
        await authorize();
        if (selected === roomId && selection === selectionRevision)
          socket.emit("room", view(r, p.id));
      } catch {
        if (selected === roomId && selection === selectionRevision)
          socket.emit("room_error", "Session or room unavailable");
      } finally {
        reading = false;
      }
    }, 2000);
    socket.on("disconnect", () => clearInterval(timer));
  });
  return io;
}
