// Independent Yaarzo implementations of public board/card-game mechanics.
// Only the application's DTO/action contract is preserved, not third-party code.
import { createHash } from "node:crypto";
import type { IPlayer, GameState, GameAction, ActionResult, IGameRuleset } from "./interfaces";
import { MONOPOLY_BOARD } from "../../../../src/lib/games/monopoly-board";
const COLORS = ["red", "blue", "green", "yellow"];
const requireRule = (ok: unknown, message: string): void => {
  if (!ok) throw Error(message);
};
const integer = (v: unknown, min: number, max: number) => {
  requireRule(
    typeof v === "number" && Number.isInteger(v) && v >= min && v <= max,
    "Invalid numeric action",
  );
  return v as number;
};
function random(s: GameState, max: number): number {
  const hash = createHash("sha256").update(`yaarzo-dice:${s.rngState}`).digest();
  s.rngState = hash.toString("hex");
  // Rejection sampling, never biased modulo a die/deck size.
  const limit = Math.floor(0x100000000 / max) * max;
  const value = hash.readUInt32BE();
  return value < limit ? value % max : random(s, max);
}
const dice = (s: GameState) => random(s, 6) + 1;
function shuffle<T>(s: GameState, cards: T[]) {
  for (let i = cards.length - 1; i > 0; i--) {
    const j = random(s, i + 1);
    [cards[i], cards[j]] = [cards[j]!, cards[i]!];
  }
  return cards;
}
function base(
  type: string,
  players: IPlayer[],
  config: Record<string, any>,
  seed: number,
  subState: string,
  data: Record<string, any>,
): GameState {
  requireRule(players.length >= 2 && players.length <= 6, "Two to six players required");
  requireRule(new Set(players.map((p) => p.id)).size === players.length, "Duplicate players");
  return {
    gameType: type,
    gameId: config["gameId"],
    players: structuredClone(players),
    status: "ACTIVE",
    activePlayerId: players[0]!.id,
    turnOrder: players.map((p) => p.id),
    turnIndex: 0,
    subState,
    rngState: config["rngSeed"] ?? String(seed),
    winnerId: null,
    historyLength: 0,
    gameSpecificState: data,
  };
}
function next(s: GameState, steps = 1, direction = 1) {
  for (let n = 0; n < steps; n++) {
    do {
      s.turnIndex = (s.turnIndex + direction + s.turnOrder.length) % s.turnOrder.length;
    } while (s.gameSpecificState["bankrupt"]?.[s.turnOrder[s.turnIndex]!]);
  }
  s.activePlayerId = s.turnOrder[s.turnIndex]!;
}
abstract class Rules implements IGameRuleset {
  abstract gameType: string;
  abstract initialize(players: IPlayer[], config: Record<string, any>, seed: number): GameState;
  abstract apply(s: GameState, a: GameAction): void;
  processAction(state: GameState, a: GameAction): ActionResult {
    try {
      requireRule(state.status === "ACTIVE", "Match is not active");
      requireRule(
        state.players.some((p) => p.id === a.playerId),
        "Not a player",
      );
      const s = structuredClone(state);
      this.apply(s, a);
      const winner = this.checkWinConditions(s);
      if (winner) {
        s.status = "GAME_OVER";
        s.winnerId = winner;
      }
      return {
        isValid: true,
        newState: s,
        events: [{ type: a.type, playerId: a.playerId, payload: {} }],
      };
    } catch (error) {
      return {
        isValid: false,
        error: error instanceof Error ? error.message : "Invalid action",
        events: [],
      };
    }
  }
  turn(s: GameState, a: GameAction) {
    requireRule(s.activePlayerId === a.playerId, "It is not this player’s turn");
  }
  getPlayerState(state: GameState, _actor: string): Record<string, any> {
    return structuredClone(state);
  }
  checkWinConditions(s: GameState): string | null {
    return s.winnerId;
  }
}
export function assignLudoSeatColors<T extends IPlayer>(players: T[], _max: number): T[] {
  return players.map((p, i) => ({
    ...p,
    color: ["#a855f7", "#3b82f6", "#22c55e", "#eab308", "#f97316", "#ec4899"][i],
  }));
}
export class SnakesLaddersRuleset extends Rules {
  gameType = "SNAKES_LADDERS";
  initialize(p: IPlayer[], c: Record<string, any>, seed: number) {
    return base(this.gameType, p, c, seed, "WAITING_FOR_ROLL", {
      positions: Object.fromEntries(p.map((p) => [p.id, 1])),
      snakes: { 96: 72, 87: 65, 73: 54, 61: 39, 48: 29, 32: 12 },
      ladders: { 4: 22, 9: 30, 20: 41, 35: 57, 50: 69, 66: 88, 79: 94 },
      lastRoll: 0,
    });
  }
  apply(s: GameState, a: GameAction) {
    this.turn(s, a);
    requireRule(a.type === "ROLL_DICE" && s.subState === "WAITING_FOR_ROLL", "Roll required");
    const d = s.gameSpecificState;
    const roll = dice(s);
    d["lastRoll"] = roll;
    let position = d["positions"][a.playerId] + roll;
    if (position <= 100) {
      position = d["snakes"][position] ?? d["ladders"][position] ?? position;
      d["positions"][a.playerId] = position;
    }
    if (position === 100) s.winnerId = a.playerId;
    else if (roll !== 6) next(s);
  }
}
export class LudoRuleset extends Rules {
  gameType = "LUDO";
  initialize(p: IPlayer[], c: Record<string, any>, seed: number) {
    return base(this.gameType, p, c, seed, "WAITING_FOR_ROLL", {
      tokens: Object.fromEntries(p.map((p) => [p.id, [-1, -1, -1, -1]])),
      maxPlayers: c["maxPlayers"],
      lastRoll: 0,
      consecutiveSixes: 0,
    });
  }
  apply(s: GameState, a: GameAction) {
    this.turn(s, a);
    const d = s.gameSpecificState;
    const track = d["maxPlayers"] === 6 ? 78 : 52,
      home = track + 5;
    if (a.type === "ROLL_DICE") {
      requireRule(s.subState === "WAITING_FOR_ROLL", "Move before rolling again");
      const roll = dice(s);
      d["lastRoll"] = roll;
      d["consecutiveSixes"] = roll === 6 ? d["consecutiveSixes"] + 1 : 0;
      if (d["consecutiveSixes"] === 3) {
        d["consecutiveSixes"] = 0;
        next(s);
        return;
      }
      if (
        d["tokens"][a.playerId].some((t: number) =>
          t < 0 ? roll === 6 : t < home && t + roll <= home,
        )
      )
        s.subState = "WAITING_FOR_TOKEN_MOVE";
      else {
        if (roll !== 6) next(s);
      }
    } else if (a.type === "MOVE_TOKEN") {
      requireRule(s.subState === "WAITING_FOR_TOKEN_MOVE", "Roll before moving");
      const i = integer(a.payload["tokenIndex"], 0, 3),
        tokens: number[] = d["tokens"][a.playerId],
        old = tokens[i]!,
        roll = d["lastRoll"];
      requireRule(old < 0 ? roll === 6 : old < home && old + roll <= home, "Token cannot move");
      const position = old < 0 ? 0 : old + roll;
      tokens[i] = position;
      let capture = false;
      if (position < track) {
        const seat = s.turnOrder.indexOf(a.playerId),
          offset = track / (d["maxPlayers"] === 6 ? 6 : 4);
        const cell = (seat * offset + position) % track;
        const safe = cell % offset === 0 || cell % offset === 8;
        if (!safe)
          for (const id of s.turnOrder) {
            if (id === a.playerId) continue;
            const otherSeat = s.turnOrder.indexOf(id);
            for (let k = 0; k < 4; k++) {
              const t = d["tokens"][id][k];
              if (t >= 0 && t < track && (t + otherSeat * offset) % track === cell) {
                d["tokens"][id][k] = -1;
                capture = true;
              }
            }
          }
      }
      if (tokens.every((t) => t === home)) s.winnerId = a.playerId;
      s.subState = "WAITING_FOR_ROLL";
      if (roll !== 6 && !capture && position !== home) {
        d["consecutiveSixes"] = 0;
        next(s);
      }
    } else throw Error("Unsupported Ludo action");
  }
}
export type UnoCard = { color: string; value: string };
export class UnoRuleset extends Rules {
  gameType = "UNO";
  initialize(p: IPlayer[], c: Record<string, any>, seed: number) {
    const s = base(this.gameType, p, c, seed, "WAITING_FOR_PLAY", {
      hands: {},
      deck: [],
      discardPile: [],
      direction: 1,
      currentColor: "red",
      pendingDrawCount: 0,
      unoDeclared: {},
      challengeTarget: null,
      drawnIndex: null,
    });
    const deck: UnoCard[] = [];
    for (const color of COLORS) {
      deck.push({ color, value: "0" });
      for (const value of ["1", "2", "3", "4", "5", "6", "7", "8", "9", "skip", "reverse", "draw2"])
        for (let n = 0; n < 2; n++) deck.push({ color, value });
    }
    for (let n = 0; n < 4; n++)
      deck.push({ color: "wild", value: "wild" }, { color: "wild", value: "wildDraw4" });
    shuffle(s, deck);
    const d = s.gameSpecificState;
    for (const player of p) d["hands"][player.id] = deck.splice(0, 7);
    const start = deck.findIndex((card) => /^\d$/.test(card.value));
    const card = deck.splice(start, 1)[0]!;
    d["deck"] = deck;
    d["discardPile"] = [card];
    d["currentCard"] = card;
    d["currentColor"] = card.color;
    return s;
  }
  draw(s: GameState, id: string, count: number) {
    const d = s.gameSpecificState;
    for (let i = 0; i < count; i++) {
      if (!d["deck"].length) {
        const top = d["discardPile"].pop();
        d["deck"] = shuffle(s, d["discardPile"]);
        d["discardPile"] = [top];
      }
      requireRule(d["deck"].length, "No cards available");
      d["hands"][id].push(d["deck"].pop());
    }
    d["unoDeclared"][id] = false;
  }
  apply(s: GameState, a: GameAction) {
    const d = s.gameSpecificState,
      hand: UnoCard[] = d["hands"][a.playerId];
    if (a.type === "DECLARE_UNO") {
      requireRule(hand.length === 1 || hand.length === 2, "UNO requires one or two cards");
      d["unoDeclared"][a.playerId] = true;
      if (d["challengeTarget"] === a.playerId) d["challengeTarget"] = null;
      return;
    }
    if (a.type === "CHALLENGE_UNO") {
      const target = a.payload["targetPlayerId"];
      requireRule(
        target !== a.playerId &&
          d["challengeTarget"] === target &&
          d["hands"][target]?.length === 1 &&
          !d["unoDeclared"][target],
        "No eligible UNO challenge",
      );
      this.draw(s, target, 2);
      d["challengeTarget"] = null;
      return;
    }
    this.turn(s, a);
    requireRule(["WAITING_FOR_PLAY", "PLAY_OR_PASS"].includes(s.subState), "Invalid card phase");
    if (a.type === "DRAW_CARD") {
      d["challengeTarget"] = null;
      if (d["pendingDrawCount"] > 0) {
        this.draw(s, a.playerId, d["pendingDrawCount"]);
        d["pendingDrawCount"] = 0;
        next(s, 1, d["direction"]);
        s.subState = "WAITING_FOR_PLAY";
        return;
      }
      if (s.subState === "PLAY_OR_PASS") {
        next(s, 1, d["direction"]);
        s.subState = "WAITING_FOR_PLAY";
        d["drawnIndex"] = null;
        return;
      }
      this.draw(s, a.playerId, 1);
      d["drawnIndex"] = hand.length - 1;
      s.subState = "PLAY_OR_PASS";
      return;
    }
    requireRule(a.type === "PLAY_CARD" && d["pendingDrawCount"] === 0, "Draw the penalty first");
    const index = integer(a.payload["cardIndex"], 0, hand.length - 1),
      card = hand[index]!;
    requireRule(
      s.subState !== "PLAY_OR_PASS" || index === d["drawnIndex"],
      "Only the drawn card may be played",
    );
    requireRule(
      card.color === "wild" ||
        card.color === d["currentColor"] ||
        card.value === d["currentCard"].value,
      "Card does not match",
    );
    if (card.value === "wildDraw4")
      requireRule(
        !hand.some((c, i) => i !== index && c.color === d["currentColor"]),
        "Wild draw four requires no matching color",
      );
    const color = card.color === "wild" ? a.payload["selectedColor"] : card.color;
    requireRule(COLORS.includes(color), "Choose a wild color");
    hand.splice(index, 1);
    d["discardPile"].push(card);
    d["currentCard"] = card;
    d["currentColor"] = color;
    d["drawnIndex"] = null;
    d["challengeTarget"] = hand.length === 1 && !d["unoDeclared"][a.playerId] ? a.playerId : null;
    if (hand.length !== 1) d["unoDeclared"][a.playerId] = false;
    if (hand.length === 0) {
      s.winnerId = a.playerId;
      return;
    }
    let steps = 1;
    if (card.value === "reverse") {
      d["direction"] *= -1;
      if (s.players.length === 2) steps = 2;
    }
    if (card.value === "skip") steps = 2;
    if (card.value === "draw2") d["pendingDrawCount"] = 2;
    if (card.value === "wildDraw4") d["pendingDrawCount"] = 4;
    next(s, steps, d["direction"]);
    s.subState = "WAITING_FOR_PLAY";
  }
  override getPlayerState(s: GameState, actor: string) {
    const copy = structuredClone(s);
    const d = copy.gameSpecificState;
    for (const id of copy.turnOrder) if (id !== actor) d["hands"][id] = d["hands"][id].length;
    d["deck"] = d["deck"].length;
    return copy;
  }
}
type TradeSide = { cash: number; properties: number[] };
export class MonopolyRuleset extends Rules {
  gameType = "MONOPOLY";
  initialize(p: IPlayer[], c: Record<string, any>, seed: number) {
    const properties: Record<number, any> = {};
    MONOPOLY_BOARD.forEach((space, i) => {
      if (space.price && ["property", "railroad", "utility"].includes(space.type))
        properties[i] = { ownerId: null, houses: 0, mortgaged: false };
    });
    return base(this.gameType, p, c, seed, "WAITING_FOR_ROLL", {
      positions: Object.fromEntries(p.map((p) => [p.id, 0])),
      cash: Object.fromEntries(p.map((p) => [p.id, 1500])),
      bankrupt: {},
      jail: {},
      properties,
      lastRoll: 0,
      diceRoll: 0,
      doubles: 0,
      extraRoll: false,
      auction: null,
      activeTrade: null,
      debtOwedTo: null,
      eliminationOrder: [],
      chanceDeck: [],
      communityChestDeck: [],
    });
  }
  override checkWinConditions(s: GameState) {
    const alive = s.turnOrder.filter((id) => !s.gameSpecificState["bankrupt"][id]);
    return alive.length === 1 ? alive[0]! : s.winnerId;
  }
  pay(s: GameState, id: string, amount: number, to: string | null) {
    const d = s.gameSpecificState;
    d["cash"][id] -= amount;
    if (to) d["cash"][to] += amount;
    if (d["cash"][id] < 0) {
      d["debtOwedTo"] = to ?? "bank";
      s.subState = "DEBT_OR_BANKRUPT";
    }
  }
  ownGroup(s: GameState, id: string, index: number) {
    const group = MONOPOLY_BOARD[index]?.group;
    return (
      !!group &&
      MONOPOLY_BOARD.every(
        (p, i) => p.group !== group || s.gameSpecificState["properties"][i]?.ownerId === id,
      )
    );
  }
  land(s: GameState, id: string) {
    const d = s.gameSpecificState,
      index = d["positions"][id],
      space = MONOPOLY_BOARD[index]!,
      prop = d["properties"][index];
    s.subState = "TURN_END";
    if (space.type === "go_to_jail") {
      d["positions"][id] = 10;
      d["jail"][id] = 1;
      d["extraRoll"] = false;
      return;
    }
    if (space.type === "tax") {
      this.pay(s, id, space.price ?? 100, null);
      return;
    }
    if (space.type === "chance" || space.type === "community_chest") {
      const card = random(s, 6);
      if (card === 0) {
        d["cash"][id] += 100;
      } else if (card === 1) {
        this.pay(s, id, 50, null);
      } else if (card === 2) {
        d["positions"][id] = 0;
        d["cash"][id] += 200;
      } else if (card === 3) {
        d["positions"][id] = 10;
        d["jail"][id] = 1;
        d["extraRoll"] = false;
      } else if (card === 4) {
        d["cash"][id] += 50;
      } else {
        d["cash"][id] += 25;
      }
      d["lastCard"] = card;
      return;
    }
    if (!prop) return;
    if (!prop.ownerId) {
      s.subState = "BUY_OR_AUCTION";
      return;
    }
    if (prop.ownerId === id || prop.mortgaged) return;
    let rent = space.rent?.[prop.houses] ?? 10;
    if (space.type === "railroad") {
      const count = MONOPOLY_BOARD.filter(
        (p, i) => p.type === "railroad" && d["properties"][i]?.ownerId === prop.ownerId,
      ).length;
      rent = 25 * 2 ** (count - 1);
    } else if (space.type === "utility") {
      const count = MONOPOLY_BOARD.filter(
        (p, i) => p.type === "utility" && d["properties"][i]?.ownerId === prop.ownerId,
      ).length;
      rent = d["diceRoll"] * (count === 2 ? 10 : 4);
    } else if (prop.houses === 0 && this.ownGroup(s, prop.ownerId, index)) rent *= 2;
    this.pay(s, id, rent, prop.ownerId);
  }
  auction(s: GameState) {
    const d = s.gameSpecificState;
    d["auction"] = {
      space: d["positions"][s.activePlayerId],
      eligible: s.turnOrder.filter((id) => !d["bankrupt"][id]),
      highest: 0,
      bidder: null,
    };
    s.subState = "AUCTION";
  }
  settleAuction(s: GameState) {
    const d = s.gameSpecificState,
      auction = d["auction"];
    if (auction.eligible.length > 1) return;
    if (auction.bidder) {
      d["properties"][auction.space].ownerId = auction.bidder;
      d["cash"][auction.bidder] -= auction.highest;
    }
    d["auction"] = null;
    s.subState = "TURN_END";
  }
  side(s: GameState, id: string, raw: unknown): TradeSide {
    requireRule(raw && typeof raw === "object", "Invalid trade");
    const v = raw as TradeSide;
    const cash = integer(v.cash, 0, 10000000);
    requireRule(Array.isArray(v.properties) && v.properties.length <= 28, "Invalid properties");
    const properties = v.properties.map((p) => integer(p, 0, MONOPOLY_BOARD.length - 1));
    requireRule(
      new Set(properties).size === properties.length && s.gameSpecificState["cash"][id] >= cash,
      "Invalid trade balance",
    );
    for (const i of properties) {
      const p = s.gameSpecificState["properties"][i];
      requireRule(p?.ownerId === id && !p.houses, "Trade ownership or buildings changed");
    }
    return { cash, properties };
  }
  trade(s: GameState, a: GameAction) {
    const d = s.gameSpecificState,
      old = d["activeTrade"];
    requireRule(
      !d["bankrupt"][a.playerId] && !["AUCTION", "DEBT_OR_BANKRUPT"].includes(s.subState),
      "Trade not available",
    );
    if (a.type === "INITIATE_TRADE" || a.type === "COUNTER_TRADE") {
      requireRule(
        a.type === "INITIATE_TRADE" ? !old : old?.receiver === a.playerId,
        "Trade not available",
      );
      const target = a.type === "COUNTER_TRADE" ? old.proposer : a.payload["targetPlayerId"];
      requireRule(
        target !== a.playerId && s.turnOrder.includes(target) && !d["bankrupt"][target],
        "Invalid trade recipient",
      );
      d["activeTrade"] = {
        proposer: a.playerId,
        receiver: target,
        offer: this.side(s, a.playerId, a.payload["offer"]),
        request: this.side(s, target, a.payload["request"]),
      };
      return;
    }
    requireRule(old?.receiver === a.playerId, "Only the recipient can respond");
    if (a.type === "ACCEPT_TRADE") {
      const offer = this.side(s, old.proposer, old.offer),
        request = this.side(s, old.receiver, old.request);
      d["cash"][old.proposer] += request.cash - offer.cash;
      d["cash"][old.receiver] += offer.cash - request.cash;
      for (const i of offer.properties) d["properties"][i].ownerId = old.receiver;
      for (const i of request.properties) d["properties"][i].ownerId = old.proposer;
    } else requireRule(a.type === "REJECT_TRADE", "Invalid trade response");
    d["activeTrade"] = null;
  }
  apply(s: GameState, a: GameAction) {
    const d = s.gameSpecificState,
      id = a.playerId;
    requireRule(!d["bankrupt"][id], "Player eliminated");
    if (["INITIATE_TRADE", "COUNTER_TRADE", "ACCEPT_TRADE", "REJECT_TRADE"].includes(a.type)) {
      this.trade(s, a);
      return;
    }
    if (a.type === "BID" || a.type === "FOLD") {
      const auction = d["auction"];
      requireRule(
        s.subState === "AUCTION" && auction?.eligible.includes(id),
        "No eligible auction",
      );
      if (a.type === "BID") {
        const amount = integer(a.payload["amount"], 1, 10000000);
        requireRule(
          amount > auction.highest && amount <= d["cash"][id],
          "Bid exceeds cash or current bid",
        );
        auction.highest = amount;
        auction.bidder = id;
      } else {
        requireRule(auction.bidder !== id, "Highest bidder cannot fold");
        auction.eligible = auction.eligible.filter((p: string) => p !== id);
      }
      this.settleAuction(s);
      return;
    }
    this.turn(s, a);
    requireRule(!d["activeTrade"], "Resolve the trade first");
    if (a.type === "ROLL_DICE") {
      requireRule(s.subState === "WAITING_FOR_ROLL", "Not waiting for dice");
      const first = dice(s),
        second = dice(s),
        sum = first + second;
      d["lastRoll"] = sum;
      d["diceRoll"] = sum;
      d["extraRoll"] = first === second;
      d["doubles"] = first === second ? d["doubles"] + 1 : 0;
      if (d["jail"][id]) {
        if (first === second) {
          delete d["jail"][id];
          d["extraRoll"] = false;
        } else if (d["jail"][id] >= 3) {
          delete d["jail"][id];
          this.pay(s, id, 50, null);
          if (d["cash"][id] < 0) return;
        } else {
          d["jail"][id]++;
          d["extraRoll"] = false;
          s.subState = "TURN_END";
          return;
        }
      }
      if (d["doubles"] >= 3) {
        d["positions"][id] = 10;
        d["jail"][id] = 1;
        d["extraRoll"] = false;
        s.subState = "TURN_END";
        return;
      }
      const position = d["positions"][id] + sum;
      if (position >= MONOPOLY_BOARD.length) d["cash"][id] += 200;
      d["positions"][id] = position % MONOPOLY_BOARD.length;
      this.land(s, id);
      return;
    }
    if (a.type === "PAY_JAIL_FINE") {
      requireRule(
        s.subState === "WAITING_FOR_ROLL" && d["jail"][id] && d["cash"][id] >= 50,
        "Cannot pay jail fine",
      );
      d["cash"][id] -= 50;
      delete d["jail"][id];
      return;
    }
    if (a.type === "BUY_PROPERTY") {
      requireRule(s.subState === "BUY_OR_AUCTION", "No property offered");
      const i = d["positions"][id],
        space = MONOPOLY_BOARD[i]!,
        prop = d["properties"][i];
      requireRule(!prop.ownerId && d["cash"][id] >= space.price!, "Cannot afford property");
      d["cash"][id] -= space.price!;
      prop.ownerId = id;
      s.subState = "TURN_END";
      return;
    }
    if (a.type === "END_TURN") {
      requireRule(["TURN_END", "BUY_OR_AUCTION"].includes(s.subState), "Turn cannot end");
      if (s.subState === "BUY_OR_AUCTION") {
        this.auction(s);
        return;
      }
      if (!d["extraRoll"]) {
        next(s);
        d["doubles"] = 0;
      }
      d["extraRoll"] = false;
      s.subState = "WAITING_FOR_ROLL";
      return;
    }
    if (a.type === "DECLARE_BANKRUPTCY") {
      requireRule(
        s.subState === "DEBT_OR_BANKRUPT" && d["cash"][id] < 0,
        "Bankruptcy requires unpaid debt",
      );
      const to = d["debtOwedTo"];
      d["bankrupt"][id] = true;
      for (const p of Object.values(d["properties"]) as any[])
        if (p.ownerId === id) {
          p.ownerId = to === "bank" ? null : to;
          p.houses = 0;
          if (to === "bank") p.mortgaged = false;
        }
      d["cash"][id] = 0;
      d["activeTrade"] = null;
      next(s);
      s.subState = "WAITING_FOR_ROLL";
      return;
    }
    requireRule(
      ["MORTGAGE", "UNMORTGAGE", "SELL_PROPERTY", "BUILD_HOUSE", "SELL_HOUSE"].includes(a.type) &&
        ["TURN_END", "WAITING_FOR_ROLL", "DEBT_OR_BANKRUPT"].includes(s.subState),
      "Invalid property action",
    );
    const i = integer(a.payload["spaceIndex"], 0, MONOPOLY_BOARD.length - 1),
      space = MONOPOLY_BOARD[i]!,
      prop = d["properties"][i];
    requireRule(prop?.ownerId === id, "Not your property");
    const group = MONOPOLY_BOARD.map((p, i) =>
        p.group === space.group && p.type === "property" ? i : -1,
      ).filter((i) => i >= 0),
      cost = space.houseCost ?? 50,
      mortgage = space.mortgageValue ?? Math.floor(space.price! / 2);
    if (a.type === "MORTGAGE") {
      requireRule(
        !prop.mortgaged && !prop.houses && group.every((i) => !d["properties"][i].houses),
        "Sell group buildings first",
      );
      prop.mortgaged = true;
      d["cash"][id] += mortgage;
    }
    if (a.type === "UNMORTGAGE") {
      const fee = Math.ceil(mortgage * 1.1);
      requireRule(prop.mortgaged && d["cash"][id] >= fee, "Cannot redeem mortgage");
      prop.mortgaged = false;
      d["cash"][id] -= fee;
    }
    if (a.type === "SELL_PROPERTY") {
      requireRule(
        !prop.houses && group.every((i) => !d["properties"][i].houses),
        "Sell group buildings first",
      );
      d["cash"][id] += prop.mortgaged ? 0 : mortgage;
      prop.ownerId = null;
      prop.mortgaged = false;
    }
    if (a.type === "BUILD_HOUSE") {
      requireRule(
        space.type === "property" &&
          this.ownGroup(s, id, i) &&
          group.every((i) => !d["properties"][i].mortgaged) &&
          prop.houses < 5 &&
          d["cash"][id] >= cost &&
          group.every((i) => d["properties"][i].houses >= prop.houses),
        "Build evenly on a fully owned unmortgaged group",
      );
      prop.houses++;
      d["cash"][id] -= cost;
    }
    if (a.type === "SELL_HOUSE") {
      requireRule(
        prop.houses > 0 && group.every((i) => d["properties"][i].houses <= prop.houses),
        "Sell evenly",
      );
      prop.houses--;
      d["cash"][id] += Math.floor(cost / 2);
    }
    if (s.subState === "DEBT_OR_BANKRUPT" && d["cash"][id] >= 0) {
      d["debtOwedTo"] = null;
      s.subState = "TURN_END";
    }
  }
}
// Legal-action chooser for engine tests; production never schedules unattended bots.
export function chooseBotAction(
  s: GameState,
  actor: string,
  rules: IGameRuleset,
  _random?: () => number,
): GameAction | null {
  const candidates: { type: string; payload: Record<string, any> }[] = [];
  if (s.gameType === "MONOPOLY") {
    const data = s.gameSpecificState;
    const trade = data["activeTrade"];
    if (trade) {
      for (const type of ["ACCEPT_TRADE", "REJECT_TRADE"]) {
        const reply = { type, playerId: trade.receiver, payload: {}, timestamp: 0 };
        if (rules.processAction(s, reply).isValid) return reply;
      }
    }
    const auction = data["auction"];
    if (auction) {
      for (const id of auction.eligible as string[]) {
        const move = {
          type: auction.bidder ? "FOLD" : "BID",
          playerId: id,
          payload: { amount: 1 },
          timestamp: 0,
        };
        if (rules.processAction(s, move).isValid) return move;
      }
    }
    for (let index = 0; index < MONOPOLY_BOARD.length; index++) {
      candidates.push({ type: "BUILD_HOUSE", payload: { spaceIndex: index } });
      const space = MONOPOLY_BOARD[index]!;
      const owner = data["properties"][index]?.ownerId;
      if (
        space.group &&
        owner &&
        owner !== actor &&
        MONOPOLY_BOARD.some(
          (p, i) => p.group === space.group && data["properties"][i]?.ownerId === actor,
        )
      )
        candidates.push({
          type: "INITIATE_TRADE",
          payload: {
            targetPlayerId: owner,
            offer: { cash: (space.price ?? 0) + 50, properties: [] },
            request: { cash: 0, properties: [index] },
          },
        });
    }
  }
  if (s.gameType === "UNO") {
    const hand = s.gameSpecificState["hands"][actor] ?? [];
    hand.forEach((_c: unknown, i: number) =>
      candidates.push({ type: "PLAY_CARD", payload: { cardIndex: i, selectedColor: "red" } }),
    );
    candidates.push({ type: "DRAW_CARD", payload: {} });
  } else if (s.gameType === "LUDO") {
    for (let i = 0; i < 4; i++) candidates.push({ type: "MOVE_TOKEN", payload: { tokenIndex: i } });
    candidates.push({ type: "ROLL_DICE", payload: {} });
  } else {
    for (const type of ["ROLL_DICE", "BUY_PROPERTY", "END_TURN", "DECLARE_BANKRUPTCY", "FOLD"])
      candidates.push({ type, payload: {} });
  }
  for (const candidate of candidates) {
    const a = { ...candidate, playerId: actor, timestamp: 0 };
    if (rules.processAction(s, a).isValid) return a;
  }
  return null;
}
