import { test, expect } from "bun:test";
import { createRoom, joinRoom, start, act, view, results } from "../core";
import { chooseBotAction } from "./independent";
import { rulesFor, type GameType } from "../core";
const a = { id: "11111111-1111-4111-8111-111111111111", name: "A", ready: true, isBot: false };
const b = { id: "22222222-2222-4222-8222-222222222222", name: "B", ready: true, isBot: false };
function setup(type: GameType) {
  const room = createRoom(a, type, false, 2);
  joinRoom(room, b);
  room.players[1]!.ready = true;
  start(room, a.id, 0);
  return room;
}
test("every independent engine refuses outsider and unsupported actions without mutation", () => {
  for (const type of ["LUDO", "UNO", "MONOPOLY", "SNAKES_LADDERS"] as const) {
    const r = setup(type),
      before = JSON.stringify(r);
    expect(() => act(r, b.id, "NOT_A_MOVE", {})).toThrow();
    expect(() => act(r, "outsider", "ROLL_DICE", {})).toThrow();
    expect(JSON.stringify(r)).toBe(before);
  }
});
test("independent UNO builds a 108-card deck and deals seven cards to each identity", () => {
  const r = setup("UNO"),
    d = r.state!.gameSpecificState;
  expect(d.hands[a.id].length).toBe(7);
  expect(d.hands[b.id].length).toBe(7);
  expect(d.deck.length + d.discardPile.length + 14).toBe(108);
  expect(view(r, a.id).gameState!.gameSpecificState.deck).toBe(93);
});
test("UNO draw penalties cannot be bypassed by playing another card", () => {
  const r = setup("UNO");
  r.state!.gameSpecificState.pendingDrawCount = 4;
  expect(() => act(r, a.id, "PLAY_CARD", { cardIndex: 0, selectedColor: "red" })).toThrow();
  act(r, a.id, "DRAW_CARD", {});
  expect(r.state!.gameSpecificState.hands[a.id].length).toBe(11);
  expect(r.state!.activePlayerId).toBe(b.id);
});
test("UNO wild draw four cannot be used while a matching color is held", () => {
  const r = setup("UNO"),
    d = r.state!.gameSpecificState;
  d.currentColor = "red";
  d.hands[a.id] = [
    { color: "wild", value: "wildDraw4" },
    { color: "red", value: "3" },
  ];
  expect(() => act(r, a.id, "PLAY_CARD", { cardIndex: 0, selectedColor: "blue" })).toThrow();
});
test("UNO may only play the freshly drawn card in the draw-or-pass phase", () => {
  const r = setup("UNO"),
    d = r.state!.gameSpecificState;
  r.state!.subState = "PLAY_OR_PASS";
  d.drawnIndex = 1;
  d.hands[a.id] = [
    { color: "red", value: "3" },
    { color: "red", value: "4" },
  ];
  d.currentColor = "red";
  expect(() => act(r, a.id, "PLAY_CARD", { cardIndex: 0 })).toThrow();
  act(r, a.id, "PLAY_CARD", { cardIndex: 1 });
  expect(d.hands[a.id]).toHaveLength(2);
  expect(r.state!.gameSpecificState.hands[a.id]).toHaveLength(1);
});
test("UNO challenges are limited to the immediately eligible undeclared one-card player", () => {
  const r = setup("UNO"),
    d = r.state!.gameSpecificState;
  d.hands[b.id] = [{ color: "red", value: "3" }];
  expect(() => act(r, a.id, "CHALLENGE_UNO", { targetPlayerId: b.id })).toThrow();
  d.challengeTarget = b.id;
  act(r, a.id, "CHALLENGE_UNO", { targetPlayerId: b.id });
  expect(r.state!.gameSpecificState.hands[b.id]).toHaveLength(3);
  expect(() => act(r, a.id, "CHALLENGE_UNO", { targetPlayerId: b.id })).toThrow();
});
test("Ludo requires six for base exit and exact home arrival", () => {
  const r = setup("LUDO"),
    s = r.state!,
    d = s.gameSpecificState;
  s.subState = "WAITING_FOR_TOKEN_MOVE";
  d.lastRoll = 5;
  expect(() => act(r, a.id, "MOVE_TOKEN", { tokenIndex: 0 })).toThrow();
  d.tokens[a.id][0] = 56;
  d.lastRoll = 2;
  expect(() => act(r, a.id, "MOVE_TOKEN", { tokenIndex: 0 })).toThrow();
  d.lastRoll = 1;
  act(r, a.id, "MOVE_TOKEN", { tokenIndex: 0 });
  expect(r.state!.gameSpecificState.tokens[a.id][0]).toBe(57);
});
test("Ludo captures opposing tokens on a shared non-safe cell", () => {
  const r = setup("LUDO"),
    s = r.state!,
    d = s.gameSpecificState;
  s.subState = "WAITING_FOR_TOKEN_MOVE";
  d.lastRoll = 1;
  d.tokens[a.id][0] = 19;
  d.tokens[b.id][0] = 7;
  act(r, a.id, "MOVE_TOKEN", { tokenIndex: 0 });
  expect(r.state!.gameSpecificState.tokens[b.id][0]).toBe(-1);
  expect(r.state!.activePlayerId).toBe(a.id);
});
test("Ludo safe cells protect opposing tokens", () => {
  const r = setup("LUDO"),
    s = r.state!,
    d = s.gameSpecificState;
  s.subState = "WAITING_FOR_TOKEN_MOVE";
  d.lastRoll = 1;
  d.tokens[a.id][0] = 12;
  d.tokens[b.id][0] = 0;
  act(r, a.id, "MOVE_TOKEN", { tokenIndex: 0 });
  expect(r.state!.gameSpecificState.tokens[b.id][0]).toBe(0);
});
test("Monopoly rejects unaffordable purchases and property theft", () => {
  const r = setup("MONOPOLY"),
    s = r.state!,
    d = s.gameSpecificState;
  s.subState = "BUY_OR_AUCTION";
  d.positions[a.id] = 1;
  d.cash[a.id] = 0;
  expect(() => act(r, a.id, "BUY_PROPERTY", {})).toThrow();
  s.subState = "TURN_END";
  d.properties[1].ownerId = b.id;
  expect(() => act(r, a.id, "MORTGAGE", { spaceIndex: 1 })).toThrow();
});
test("Monopoly validates trade ownership again at acceptance", () => {
  const r = setup("MONOPOLY"),
    d = r.state!.gameSpecificState;
  d.properties[1].ownerId = a.id;
  act(r, a.id, "INITIATE_TRADE", {
    targetPlayerId: b.id,
    offer: { cash: 0, properties: [1] },
    request: { cash: 100, properties: [] },
  });
  r.state!.gameSpecificState.properties[1].ownerId = b.id;
  expect(() => act(r, b.id, "ACCEPT_TRADE", {})).toThrow();
});
test("Monopoly accepted trade exchanges both sides atomically", () => {
  const r = setup("MONOPOLY"),
    d = r.state!.gameSpecificState;
  d.properties[1].ownerId = a.id;
  act(r, a.id, "INITIATE_TRADE", {
    targetPlayerId: b.id,
    offer: { cash: 0, properties: [1] },
    request: { cash: 100, properties: [] },
  });
  act(r, b.id, "ACCEPT_TRADE", {});
  const now = r.state!.gameSpecificState;
  expect(now.properties[1].ownerId).toBe(b.id);
  expect(now.cash[a.id]).toBe(1600);
  expect(now.cash[b.id]).toBe(1400);
  expect(now.activeTrade).toBeNull();
});
test("Monopoly auctions reject overspending and settle a winning bid", () => {
  const r = setup("MONOPOLY"),
    s = r.state!,
    d = s.gameSpecificState;
  s.subState = "BUY_OR_AUCTION";
  d.positions[a.id] = 1;
  act(r, a.id, "END_TURN", {});
  expect(() => act(r, b.id, "BID", { amount: 1600 })).toThrow();
  act(r, b.id, "BID", { amount: 80 });
  act(r, a.id, "FOLD", {});
  expect(r.state!.gameSpecificState.properties[1].ownerId).toBe(b.id);
  expect(r.state!.gameSpecificState.cash[b.id]).toBe(1420);
});
test("Monopoly building requires a complete group and even development", () => {
  const r = setup("MONOPOLY"),
    s = r.state!,
    d = s.gameSpecificState;
  s.subState = "TURN_END";
  d.properties[1].ownerId = a.id;
  expect(() => act(r, a.id, "BUILD_HOUSE", { spaceIndex: 1 })).toThrow();
  d.properties[3].ownerId = a.id;
  act(r, a.id, "BUILD_HOUSE", { spaceIndex: 1 });
  expect(() => act(r, a.id, "BUILD_HOUSE", { spaceIndex: 1 })).toThrow();
});
test("all four engines finish through repeated legal actions without fabricated results", () => {
  for (const type of ["LUDO", "UNO", "MONOPOLY", "SNAKES_LADDERS"] as const) {
    const r = setup(type);
    r.state = rulesFor(type).initialize(r.players, { gameId: r.matchId, maxPlayers: 2 }, 1);
    let count = 0;
    while (r.status === "PLAYING" && count++ < 5000) {
      const s = r.state!;
      const move = chooseBotAction(s, s.activePlayerId, rulesFor(type));
      if (!move) throw Error(`${type} has no legal continuation at ${s.subState}`);
      act(r, move.playerId, move.type, move.payload);
    }
    expect(r.status).toBe("ENDED");
    expect(results(r)).toHaveLength(2);
    expect(results(r).filter((p) => p.outcome === "win")).toHaveLength(1);
  }
});

test("live scoreboards reflect authoritative UNO draws and board movement", () => {
  const r = setup("UNO");
  const before = view(r, a.id).scoreboard.find((p) => p.id === a.id)!.score;
  act(r, a.id, "DRAW_CARD", {});
  expect(view(r, a.id).scoreboard.find((p) => p.id === a.id)!.score).toBe(before + 1);
  const board = setup("SNAKES_LADDERS");
  act(board, a.id, "ROLL_DICE", {});
  expect(view(board, b.id).scoreboard.find((p) => p.id === a.id)!.score).toBe(
    board.state!.gameSpecificState.positions[a.id],
  );
});
