import { test, expect } from "bun:test";
import {
  act,
  createRoom,
  createInvite,
  joinRoom,
  start,
  view,
  results,
  standings,
  GAME_TYPES,
  rulesFor,
} from "./core";
import { chooseBotAction } from "./engine/independent";
const host = {
  id: "11111111-1111-4111-8111-111111111111",
  name: "Host",
  isBot: false,
  ready: true,
};
const guest = {
  id: "22222222-2222-4222-8222-222222222222",
  name: "Friend",
  isBot: false,
  ready: true,
};
function room(type: (typeof GAME_TYPES)[number] = "SNAKES_LADDERS") {
  const r = createRoom(host, type, false, 2);
  joinRoom(r, guest);
  r.players[1]!.ready = true;
  start(r, host.id, 0);
  return r;
}
for (const type of GAME_TYPES) {
  test(`${type}: starts with existing identities, rejects wrong turn and active replay`, () => {
    const r = room(type);
    expect(r.state?.players[0]?.id).toBe(host.id);
    expect(() => act(r, guest.id, "ROLL_DICE", {})).toThrow();
    r.status = "ENDED";
    expect(() => act(r, host.id, "ROLL_DICE", {})).toThrow();
  });
  test(`${type}: redacted views do not mutate authoritative RNG`, () => {
    const r = room(type);
    const before = JSON.stringify(r);
    expect(view(r, host.id).gameState?.["rngState"]).toBeUndefined();
    expect(JSON.stringify(r)).toBe(before);
    expect(() => view(r, "stranger")).toThrow();
  });
  test(`${type}: authoritative completed result uses distinct placements and no XP`, () => {
    const r = room(type);
    r.status = "ENDED";
    r.state!.status = "GAME_OVER";
    r.state!.winnerId = guest.id;
    const out = results(r);
    expect(out.find((p) => p.user_id === guest.id)?.placement).toBe(1);
    expect(out.find((p) => p.user_id === host.id)?.outcome).toBe("loss");
    expect(out[0]).not.toHaveProperty("xp");
    expect(out[0]).not.toHaveProperty("points");
  });
}
test("Private rooms require targeted, non-expired, single-use invitations", () => {
  const r = createRoom(host, "UNO", true, 4);
  expect(() => joinRoom(r, guest)).toThrow();
  const token = createInvite(r, host.id, guest.id);
  expect(() => joinRoom(r, { ...guest, id: "other" }, token)).toThrow();
  joinRoom(r, guest, token);
  expect(() => joinRoom(r, { ...guest, id: "other" }, token)).toThrow();
  const exp = createInvite(r, host.id, "other");
  Object.values(r.invites).forEach((i) => (i.expires = 0));
  expect(() => joinRoom(r, { ...guest, id: "other" }, exp)).toThrow();
  expect(() => createInvite(r, guest.id, null)).toThrow();
});
test("UNO exposes own cards and only opponent card counts", () => {
  const r = room("UNO");
  const v = view(r, host.id);
  const data = v.gameState!["gameSpecificState"];
  expect(Array.isArray(data.hands[host.id])).toBe(true);
  expect(typeof data.hands[guest.id]).toBe("number");
  expect(typeof data.deck).toBe("number");
});
test("Ludo six-player scoring uses 83 rather than 57", () => {
  const r = createRoom(host, "LUDO", false, 6);
  joinRoom(r, guest);
  r.players[1]!.ready = true;
  start(r, host.id, 0);
  r.state!.gameSpecificState["tokens"][host.id] = [83, 83, 83, 83];
  expect(standings(r).find((p) => p.id === host.id)?.score).toBe(332);
});
test("Monopoly placements follow reverse elimination order", () => {
  const r = room("MONOPOLY");
  r.players.push({ ...guest, id: "third", name: "Third" });
  r.state!.gameSpecificState["eliminationOrder"] = [guest.id, "third"];
  r.state!.winnerId = host.id;
  r.status = "ENDED";
  expect(standings(r).map((p) => p.id)).toEqual([host.id, "third", guest.id]);
});
for (const type of GAME_TYPES) {
  test(`${type}: legal action produces persisted-ready state advancement`, () => {
    const r = room(type);
    const before = r.state!.historyLength;
    const action = chooseBotAction(r.state!, r.state!.activePlayerId, rulesFor(type), () => 0.7);
    expect(action).not.toBeNull();
    act(r, action!.playerId, action!.type, action!.payload);
    expect(r.state!.historyLength).toBe(before + 1);
    const next = chooseBotAction(r.state!, r.state!.activePlayerId, rulesFor(type), () => 0.7);
    expect(next).not.toBeNull();
    act(r, next!.playerId, next!.type, next!.payload);
    expect(r.state!.historyLength).toBe(before + 2);
  });
}
for (const type of GAME_TYPES) {
  test(`${type}: authoritative winning move finalizes match`, () => {
    const r = room(type);
    const s = r.state!;
    s.activePlayerId = host.id;
    s.turnIndex = 0;
    if (type === "SNAKES_LADDERS") {
      s.gameSpecificState["positions"][host.id] = 99;
      let seed = 1;
      while (true) {
        const simulated = rulesFor(type).processAction(
          { ...structuredClone(s), rngState: String(seed) },
          { playerId: host.id, type: "ROLL_DICE", payload: {}, timestamp: 0 },
        );
        if (simulated.newState?.winnerId === host.id) {
          s.rngState = String(seed);
          break;
        }
        seed++;
      }
      act(r, host.id, "ROLL_DICE", {});
    }
    if (type === "LUDO") {
      s.gameSpecificState["tokens"][host.id] = [57, 57, 57, 56];
      s.gameSpecificState["lastRoll"] = 1;
      s.subState = "WAITING_FOR_TOKEN_MOVE";
      act(r, host.id, "MOVE_TOKEN", { tokenIndex: 3 });
    }
    if (type === "UNO") {
      const top = s.gameSpecificState["currentCard"];
      s.gameSpecificState["hands"][host.id] = [{ ...top }];
      s.gameSpecificState["currentColor"] = top.color;
      s.gameSpecificState["pendingDrawCount"] = 0;
      s.subState = "WAITING_FOR_PLAY";
      act(r, host.id, "PLAY_CARD", { cardIndex: 0, selectedColor: "red" });
    }
    if (type === "MONOPOLY") {
      s.activePlayerId = guest.id;
      s.gameSpecificState["cash"][guest.id] = -100;
      s.gameSpecificState["debtOwedTo"] = "bank";
      s.subState = "DEBT_OR_BANKRUPT";
      act(r, guest.id, "DECLARE_BANKRUPTCY", {});
    }
    expect(r.status).toBe("ENDED");
    expect(r.state!.winnerId).toBe(host.id);
    expect(results(r).find((p) => p.user_id === host.id)?.outcome).toBe("win");
  });
}
