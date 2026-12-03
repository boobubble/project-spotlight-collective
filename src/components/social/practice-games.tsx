import { useState } from "react";
import { Dices, RotateCcw } from "lucide-react";

import { Button } from "@/components/ui/button";
import { BOARD_END, JUMPS, newSnakesGame, playSnakesTurn } from "@/lib/games/snakes-ladders";
import { FINISH, legalMoves, moveLudoToken, newLudoGame, rollLudo } from "@/lib/games/ludo";

const COLORS = ["bg-fuchsia-500", "bg-sky-500", "bg-amber-400", "bg-emerald-500"];
const NAMES = ["Pink", "Blue", "Gold", "Green"];
const die = () => (crypto.getRandomValues(new Uint8Array(1))[0]! % 6) + 1;

// Same-device practice only: no multiplayer connection, no saved result, no XP.
export function PracticeGames() {
  const [game, setGame] = useState<"snakes" | "ludo">("snakes");
  const [players, setPlayers] = useState(2);
  return (
    <section className="space-y-4 rounded-2xl border border-border bg-card/60 p-4">
      <div className="flex flex-wrap items-center gap-2">
        {(["snakes", "ludo"] as const).map((g) => (
          <Button
            key={g}
            size="sm"
            variant={game === g ? "default" : "outline"}
            onClick={() => setGame(g)}
          >
            {g === "snakes" ? "Snakes & Ladders" : "Ludo"}
          </Button>
        ))}
        <label className="ml-auto flex items-center gap-2 text-sm text-muted-foreground">
          Players
          <select
            className="rounded-md border border-border bg-background px-2 py-1 text-foreground"
            value={players}
            onChange={(e) => setPlayers(Number(e.target.value))}
          >
            {[2, 3, 4].map((n) => (
              <option key={n} value={n}>
                {n}
              </option>
            ))}
          </select>
        </label>
      </div>
      <p className="text-xs text-muted-foreground">
        Practice on this device. Online matches and XP rewards stay off until a game server is
        connected.
      </p>
      {game === "snakes" ? (
        <Snakes key={`s${players}`} players={players} />
      ) : (
        <Ludo key={`l${players}`} players={players} />
      )}
    </section>
  );
}

function Snakes({ players }: { players: number }) {
  const [state, setState] = useState(() => newSnakesGame(players));
  const rows = Array.from({ length: 10 }, (_, r) => {
    const base = (9 - r) * 10;
    const cells = Array.from({ length: 10 }, (_, c) => base + c + 1);
    return (9 - r) % 2 ? cells.reverse() : cells;
  });
  const m = state.lastMove;
  return (
    <div className="grid gap-4 md:grid-cols-[minmax(0,1fr)_14rem]">
      <div className="grid aspect-square w-full max-w-md grid-cols-10 overflow-hidden rounded-xl border border-border">
        {rows.flat().map((n) => {
          const jump = JUMPS[n];
          return (
            <div
              key={n}
              className={`relative flex flex-col items-center justify-center text-[10px] ${
                jump === undefined
                  ? n % 2
                    ? "bg-muted/40"
                    : "bg-muted/10"
                  : jump > n
                    ? "bg-emerald-500/20"
                    : "bg-rose-500/20"
              }`}
            >
              <span className="text-muted-foreground">{n}</span>
              {jump !== undefined ? (
                <span className="font-semibold">{jump > n ? `↑${jump}` : `↓${jump}`}</span>
              ) : null}
              <div className="absolute bottom-0.5 flex gap-0.5">
                {state.positions.map((p, i) =>
                  p === n ? <span key={i} className={`size-2 rounded-full ${COLORS[i]}`} /> : null,
                )}
              </div>
            </div>
          );
        })}
      </div>
      <div className="space-y-3 text-sm">
        {state.positions.map((p, i) => (
          <div key={i} className="flex items-center gap-2">
            <span className={`size-3 rounded-full ${COLORS[i]}`} />
            <span className={i === state.turn && state.winner === null ? "font-semibold" : ""}>
              {NAMES[i]}
            </span>
            <span className="ml-auto text-muted-foreground">{p === 0 ? "Start" : p}</span>
          </div>
        ))}
        <p aria-live="polite" className="min-h-10 text-muted-foreground">
          {state.winner !== null
            ? `${NAMES[state.winner]} reached ${BOARD_END} and wins!`
            : m
              ? `${NAMES[m.player]} rolled ${m.roll}${m.jump ? (m.to > m.jump ? " and climbed a ladder" : " and hit a snake") : ""}.`
              : "Roll to begin."}
        </p>
        <div className="flex gap-2">
          <Button
            disabled={state.winner !== null}
            onClick={() => setState((s) => playSnakesTurn(s, die()))}
          >
            <Dices /> Roll for {NAMES[state.turn]}
          </Button>
          <Button
            variant="outline"
            size="icon"
            aria-label="New game"
            onClick={() => setState(newSnakesGame(players))}
          >
            <RotateCcw />
          </Button>
        </div>
      </div>
    </div>
  );
}

function Ludo({ players }: { players: number }) {
  const [state, setState] = useState(() => newLudoGame(players));
  const moves = legalMoves(state);
  const label = (p: number) =>
    p === -1 ? "Yard" : p === FINISH ? "Home" : p > 50 ? `Lane ${p - 50}` : `${p + 1}`;
  return (
    <div className="space-y-4 text-sm">
      {state.tokens.map((tokens, p) => (
        <div key={p} className="grid grid-cols-[6rem_minmax(0,1fr)] items-center gap-3">
          <span
            className={`flex items-center gap-2 ${p === state.turn && state.winner === null ? "font-semibold" : ""}`}
          >
            <span className={`size-3 rounded-full ${COLORS[p]}`} /> {NAMES[p]}
          </span>
          <div className="grid grid-cols-4 gap-2">
            {tokens.map((pos, i) => {
              const movable = p === state.turn && moves.includes(i);
              return (
                <button
                  key={i}
                  type="button"
                  disabled={!movable}
                  onClick={() => setState((s) => moveLudoToken(s, i))}
                  className={`rounded-lg border px-2 py-2 text-left transition ${
                    movable
                      ? "border-primary bg-primary/15 shadow-[0_0_12px_var(--color-primary)]"
                      : "border-border bg-muted/20"
                  }`}
                >
                  <div className="h-1 overflow-hidden rounded bg-muted">
                    <div
                      className={`h-full ${COLORS[p]}`}
                      style={{ width: `${((pos + 1) / (FINISH + 1)) * 100}%` }}
                    />
                  </div>
                  <span className="mt-1 block text-xs text-muted-foreground">{label(pos)}</span>
                </button>
              );
            })}
          </div>
        </div>
      ))}
      <p aria-live="polite" className="text-muted-foreground">
        {state.winner !== null
          ? `${NAMES[state.winner]} brought every token home and wins!`
          : state.roll !== null
            ? `${NAMES[state.turn]} rolled ${state.roll}. Pick a highlighted token.`
            : `${NAMES[state.turn]} to roll. A 6 brings a token out and earns another roll.`}
      </p>
      <div className="flex gap-2">
        <Button
          disabled={state.winner !== null || state.roll !== null}
          onClick={() => setState((s) => rollLudo(s, die()))}
        >
          <Dices /> Roll for {NAMES[state.turn]}
        </Button>
        <Button
          variant="outline"
          size="icon"
          aria-label="New game"
          onClick={() => setState(newLudoGame(players))}
        >
          <RotateCcw />
        </Button>
      </div>
    </div>
  );
}
