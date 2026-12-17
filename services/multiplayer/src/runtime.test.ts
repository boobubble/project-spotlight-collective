import { test, expect } from "bun:test";
import { createServer } from "node:http";
import { randomUUID } from "node:crypto";
import { io as connect, type Socket } from "socket.io-client";
import { multiplayer, type Store } from "./runtime";
import { member, GAME_TYPES, type Room } from "./core";
const first = "11111111-1111-4111-8111-111111111111",
  second = "22222222-2222-4222-8222-222222222222";
function fixture() {
  const rooms = new Map<string, Room>(),
    receipts = new Map<string, Room>(),
    transports = new Map<string, string>();
  let commits = 0;
  const store: Store = {
    async load(id) {
      const r = rooms.get(id);
      if (!r) throw Error("missing");
      return structuredClone(r);
    },
    async create(room) {
      rooms.set(room.id, structuredClone(room));
    },
    async list() {
      return [...rooms.values()].filter((r) => !r.private && r.status === "LOBBY");
    },
    async receipt(room, actor, key) {
      return receipts.get(`${room}:${actor}:${key}`);
    },
    async commit(room, v, actor, key, transport) {
      if (transports.get(actor) !== transport) throw Error("transport_replaced");
      const old = rooms.get(room.id);
      const k = `${room.id}:${actor}:${key}`;
      if (receipts.has(k)) return receipts.get(k)!;
      if (old?.version !== v) throw Error("version_conflict");
      member(room, actor);
      const next = structuredClone({ ...room, version: v + 1 });
      rooms.set(room.id, next);
      receipts.set(k, next);
      commits++;
      return next;
    },
    async claim(actor, transport) {
      transports.set(actor, transport);
    },
    async current(actor, transport) {
      return transports.get(actor) === transport;
    },
  };
  return {
    store,
    get commits() {
      return commits;
    },
  };
}
async function startServer(store: Store) {
  const http = createServer();
  const server = multiplayer(
    http,
    store,
    {
      async verify(token) {
        if (![first, second].includes(token)) throw Error("invalid");
        return { id: token, name: token === first ? "Host" : "Friend", isBot: false, ready: false };
      },
      async friends() {
        return true;
      },
    },
    ["http://localhost:8080"],
  );
  await new Promise<void>((r) => http.listen(0, "127.0.0.1", r));
  const address = http.address() as { port: number };
  return { server, http, url: `http://127.0.0.1:${address.port}` };
}
async function client(url: string, token: string) {
  const socket = connect(url, {
    auth: { token },
    extraHeaders: { Origin: "http://localhost:8080" },
    forceNew: true,
    reconnection: false,
  });
  await new Promise<void>((resolve, reject) => {
    socket.once("connect", resolve);
    socket.once("connect_error", reject);
  });
  return socket;
}
async function send(socket: Socket, event: string, data: unknown) {
  return (await socket.timeout(3000).emitWithAck(event, data)) as {
    ok: boolean;
    room: any;
    token?: string;
    error?: string;
  };
}
for (const gameType of GAME_TYPES) {
  test(`${gameType} real sockets: private admission, synchronization, replay, supersession and cross-instance recovery`, async () => {
    const f = fixture();
    const a = await startServer(f.store);
    const b = await startServer(f.store);
    const sockets: Socket[] = [];
    try {
      const host = await client(a.url, first),
        friend = await client(b.url, second);
      sockets.push(host, friend);
      const made = await send(host, "create", { gameType, private: true, maxPlayers: 2 });
      expect(made.ok).toBe(true);
      const id = made.room.id;
      const cmd = (type: string, version: number, extra: object = {}) => ({
        roomId: id,
        version,
        requestId: randomUUID(),
        type,
        payload: {},
        ...extra,
      });
      const refused = await send(friend, "command", cmd("JOIN", 0));
      expect(refused.ok).toBe(false);
      const invited = await send(host, "command", cmd("INVITE", 0, { target: second }));
      expect(invited.token).toHaveLength(64);
      expect(JSON.stringify(invited.room)).not.toContain(invited.token!);
      const joined = await send(friend, "command", cmd("JOIN", 0, { token: invited.token }));
      expect(joined.ok).toBe(true);
      expect(joined.room.players).toHaveLength(2);
      const ready = await send(
        friend,
        "command",
        cmd("READY", joined.room.version, { ready: true }),
      );
      expect(ready.ok).toBe(true);
      const unsupported = await send(
        host,
        "command",
        cmd("START", ready.room.version, { bots: 1 }),
      );
      expect(unsupported.ok).toBe(false);
      expect(unsupported.error).toContain("Automated players");
      expect((await f.store.load(id)).status).toBe("LOBBY");
      const began = await send(host, "command", cmd("START", ready.room.version));
      expect(began.ok).toBe(true);
      if (gameType === "UNO") expect(began.room.gameState.gameSpecificState.hands[second]).toBe(7);
      const request = cmd("ACTION", began.room.version, {
        action: gameType === "UNO" ? "DRAW_CARD" : "ROLL_DICE",
      });
      const acting = began.room.gameState.activePlayerId === first ? host : friend;
      const action = await send(acting, "command", request);
      expect(action.ok).toBe(true);
      const count = f.commits;
      const replay = await send(acting, "command", request);
      expect(replay.ok).toBe(true);
      expect(f.commits).toBe(count);
      const recovered = await send(friend, "resume", id);
      expect(recovered.room.version).toBe(action.room.version);
      expect(recovered.room.gameState.rngState).toBeUndefined();
      const replacement = await client(b.url, first);
      sockets.push(replacement);
      const stale = await send(host, "command", cmd("READY", action.room.version));
      expect(stale.ok).toBe(false);
      expect(stale.error).toContain("replaced");
      const resumed = await send(replacement, "resume", id);
      expect(resumed.room.version).toBe(action.room.version);
      await a.server.close();
      await b.server.close();
      const restarted = await startServer(f.store);
      try {
        const restored = await client(restarted.url, first);
        sockets.push(restored);
        const restoredRoom = await send(restored, "resume", id);
        expect(restoredRoom.ok).toBe(true);
        expect(restoredRoom.room.version).toBe(action.room.version);
        expect(restoredRoom.room.gameState.rngState).toBeUndefined();
      } finally {
        await restarted.server.close();
        restarted.http.close();
      }
    } finally {
      for (const s of sockets) s.disconnect();
      await a.server.close();
      await b.server.close();
      a.http.close();
      b.http.close();
    }
  }, 15000);
}

test("a delayed old-room read cannot restore the previous subscription", async () => {
  const f = fixture();
  const server = await startServer(f.store);
  const host = await client(server.url, first);
  const originalLoad = f.store.load;
  let release: (() => void) | undefined;
  let entered: (() => void) | undefined;
  const blocked = new Promise<void>((resolve) => {
    entered = resolve;
  });
  const gate = new Promise<void>((resolve) => {
    release = resolve;
  });
  try {
    const firstRoom = await send(host, "create", { gameType: "UNO", private: true, maxPlayers: 2 });
    const secondRoom = await send(host, "create", {
      gameType: "LUDO",
      private: true,
      maxPlayers: 2,
    });
    f.store.load = async (id) => {
      if (id === firstRoom.room.id) {
        entered?.();
        await gate;
      }
      return originalLoad(id);
    };
    const delayed = send(host, "resume", firstRoom.room.id);
    await blocked;
    const current = await send(host, "resume", secondRoom.room.id);
    expect(current.ok).toBe(true);
    release?.();
    expect((await delayed).ok).toBe(true);
    const nextRoom = await new Promise<any>((resolve, reject) => {
      const timeout = setTimeout(() => reject(Error("No authorized current-room update")), 4000);
      host.once("room", (value) => {
        clearTimeout(timeout);
        resolve(value);
      });
    });
    expect(nextRoom.id).toBe(secondRoom.room.id);
  } finally {
    release?.();
    host.disconnect();
    await server.server.close();
    server.http.close();
  }
}, 10000);
