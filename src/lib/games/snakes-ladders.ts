// Pure Snakes & Ladders rules. No network, no rewards: results here are never authoritative.
export const BOARD_END = 100;
export const JUMPS: Readonly<Record<number, number>> = {
  // ladders
  4: 14,
  9: 31,
  20: 38,
  28: 84,
  40: 59,
  51: 67,
  63: 81,
  71: 91,
  // snakes
  17: 7,
  54: 34,
  62: 19,
  64: 60,
  87: 24,
  93: 73,
  95: 75,
  99: 78,
};

export interface SnakesState {
  positions: number[]; // 0 = not yet on board
  turn: number;
  winner: number | null;
  lastMove: { player: number; roll: number; from: number; to: number; jump: number | null } | null;
}

export function newSnakesGame(players: number): SnakesState {
  if (!Number.isInteger(players) || players < 2 || players > 4) throw new Error("players_2_to_4");
  return { positions: Array(players).fill(0), turn: 0, winner: null, lastMove: null };
}

export function playSnakesTurn(state: SnakesState, roll: number): SnakesState {
  if (state.winner !== null) return state;
  if (!Number.isInteger(roll) || roll < 1 || roll > 6) throw new Error("invalid_roll");
  const player = state.turn;
  const from = state.positions[player]!;
  let to = from + roll;
  if (to > BOARD_END) to = from; // exact roll needed to finish
  const jumped = JUMPS[to];
  const landing = jumped ?? to;
  const positions = state.positions.slice();
  positions[player] = landing;
  const winner = landing === BOARD_END ? player : null;
  return {
    positions,
    winner,
    turn: winner === null ? (player + 1) % positions.length : player,
    lastMove: { player, roll, from, to: landing, jump: jumped === undefined ? null : to },
  };
}
