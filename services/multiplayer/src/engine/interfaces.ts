// Application-owned contracts and coordinator. No TurnUp implementation retained.
export interface IPlayer {
  id: string;
  name: string;
  avatarUrl?: string;
  isBot: boolean;
  color?: string;
}
export interface GameAction {
  type: string;
  playerId: string;
  payload: Record<string, any>;
  timestamp: number;
}
export interface GameState {
  gameId: string;
  gameType: string;
  status: "LOBBY" | "INITIALIZING" | "ACTIVE" | "PAUSED" | "GAME_OVER";
  players: IPlayer[];
  activePlayerId: string;
  turnOrder: string[];
  turnIndex: number;
  subState: string;
  rngState: string;
  winnerId: string | null;
  historyLength: number;
  gameSpecificState: Record<string, any>;
}
export interface GameEvent {
  type: string;
  playerId?: string;
  payload: Record<string, any>;
}
export interface ActionResult<S extends GameState = GameState> {
  isValid: boolean;
  error?: string;
  newState?: S;
  events: GameEvent[];
}
export interface IGameRuleset<S extends GameState = GameState> {
  gameType: string;
  initialize(players: IPlayer[], config: Record<string, any>, seed: number): S;
  processAction(state: S, action: GameAction): ActionResult<S>;
  getPlayerState(state: S, actor: string): Record<string, any>;
  checkWinConditions(state: S): string | null;
}
export class GameEngineManager {
  private state!: GameState;
  constructor(private rules: IGameRuleset) {}
  initGame(players: IPlayer[], config: Record<string, any>, seed: number) {
    this.state = this.rules.initialize(players, config, seed);
    return this.state;
  }
  setCurrentState(state: GameState) {
    this.state = state;
  }
  getCurrentState() {
    return this.state;
  }
  handleIncomingAction(action: GameAction): ActionResult {
    const out = this.rules.processAction(this.state, action);
    if (out.isValid && out.newState) {
      out.newState.historyLength = this.state.historyLength + 1;
      const winner = this.rules.checkWinConditions(out.newState);
      if (winner) {
        out.newState.winnerId = winner;
        out.newState.status = "GAME_OVER";
      }
      this.state = out.newState;
    }
    return out;
  }
}
