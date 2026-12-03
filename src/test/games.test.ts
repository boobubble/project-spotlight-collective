import { describe, expect, it } from "vitest";
import { newSnakesGame, playSnakesTurn } from "@/lib/games/snakes-ladders";
import { FINISH, legalMoves, moveLudoToken, newLudoGame, rollLudo } from "@/lib/games/ludo";

describe("snakes and ladders", () => {
  it("climbs ladders and slides down snakes", () => {
    let g = playSnakesTurn(newSnakesGame(2), 4);
    expect(g.positions[0]).toBe(14);
    g = { ...g, positions: [14, 11], turn: 1 };
    expect(playSnakesTurn(g, 6).positions[1]).toBe(7);
  });
  it("needs an exact roll to finish and declares the winner", () => {
    const g = { ...newSnakesGame(2), positions: [97, 0] };
    expect(playSnakesTurn(g, 5).positions[0]).toBe(97);
    const won = playSnakesTurn(g, 3);
    expect(won.winner).toBe(0);
  });
});

describe("ludo", () => {
  it("only a six brings a token out; otherwise the turn passes", () => {
    const g = rollLudo(newLudoGame(2), 3);
    expect(g.turn).toBe(1);
    const six = rollLudo(newLudoGame(2), 6);
    expect(legalMoves(six)).toEqual([0, 1, 2, 3]);
    const moved = moveLudoToken(six, 0);
    expect(moved.tokens[0]![0]).toBe(0);
    expect(moved.turn).toBe(0); // six earns another roll
  });
  it("captures opponents on unsafe squares but not on safe ones", () => {
    const base = newLudoGame(2);
    // player 1 token at absolute 15 (relative 2); player 0 at relative 12 rolls 3 -> absolute 15
    const g = {
      ...base,
      tokens: [
        [12, -1, -1, -1],
        [2, -1, -1, -1],
      ],
      roll: 3,
    };
    expect(moveLudoToken(g, 0).tokens[1]![0]).toBe(-1);
    // player 1 on its start square (absolute 13, safe)
    const safe = {
      ...base,
      tokens: [
        [10, -1, -1, -1],
        [0, -1, -1, -1],
      ],
      roll: 3,
    };
    expect(moveLudoToken(safe, 0).tokens[1]![0]).toBe(0);
  });
  it("requires an exact roll home and wins with all tokens finished", () => {
    const g = {
      ...newLudoGame(2),
      tokens: [
        [FINISH, FINISH, FINISH, 54],
        [-1, -1, -1, -1],
      ],
      roll: 3,
    };
    expect(legalMoves(g)).toEqual([]);
    const win = moveLudoToken({ ...g, roll: 2 }, 3);
    expect(win.winner).toBe(0);
  });
});
