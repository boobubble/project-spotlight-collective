// Pure Ludo rules. Position per token: -1 yard, 0..50 shared track (relative to the
// player's start), 51..55 home column, 56 finished. No network, no rewards.
export const TRACK = 52;
export const FINISH = 56;
export const START_OFFSET = [0, 13, 26, 39] as const;
export const SAFE_SQUARES = new Set([0, 8, 13, 21, 26, 34, 39, 47]);

export interface LudoState {
  players: number;
  tokens: number[][];
  turn: number;
  roll: number | null;
  winner: number | null;
}

export function newLudoGame(players: number): LudoState {
  if (!Number.isInteger(players) || players < 2 || players > 4) throw new Error("players_2_to_4");
  return {
    players,
    tokens: Array.from({ length: players }, () => [-1, -1, -1, -1]),
    turn: 0,
    roll: null,
    winner: null,
  };
}

/** Absolute track square for a token on the shared track, else null. */
export function absoluteSquare(player: number, pos: number): number | null {
  return pos >= 0 && pos <= 50 ? (pos + START_OFFSET[player]!) % TRACK : null;
}

function target(pos: number, roll: number): number | null {
  if (pos === -1) return roll === 6 ? 0 : null;
  if (pos === FINISH) return null;
  const next = pos + roll;
  return next > FINISH ? null : next;
}

export function legalMoves(state: LudoState): number[] {
  if (state.roll === null || state.winner !== null) return [];
  const own = state.tokens[state.turn]!;
  return own.flatMap((pos, i) => (target(pos, state.roll!) === null ? [] : [i]));
}

export function rollLudo(state: LudoState, roll: number): LudoState {
  if (state.winner !== null || state.roll !== null) return state;
  if (!Number.isInteger(roll) || roll < 1 || roll > 6) throw new Error("invalid_roll");
  const next = { ...state, roll };
  // No legal move: the turn passes immediately.
  return legalMoves(next).length
    ? next
    : { ...next, roll: null, turn: (state.turn + 1) % state.players };
}

export function moveLudoToken(state: LudoState, token: number): LudoState {
  if (!legalMoves(state).includes(token)) throw new Error("illegal_move");
  const roll = state.roll!;
  const player = state.turn;
  const tokens = state.tokens.map((t) => t.slice());
  const to = target(tokens[player]![token]!, roll)!;
  tokens[player]![token] = to;
  let captured = false;
  const square = absoluteSquare(player, to);
  if (square !== null && !SAFE_SQUARES.has(square)) {
    tokens.forEach((own, p) => {
      if (p === player) return;
      own.forEach((pos, i) => {
        if (absoluteSquare(p, pos) === square) {
          own[i] = -1;
          captured = true;
        }
      });
    });
  }
  const won = tokens[player]!.every((p) => p === FINISH);
  const again = !won && (roll === 6 || captured || to === FINISH);
  return {
    ...state,
    tokens,
    roll: null,
    winner: won ? player : null,
    turn: won || again ? player : (player + 1) % state.players,
  };
}
