import type { GameAction, GameEvent, GameState, IGameRuleset } from './interfaces';
import { isLudoSafeTrackPosition } from './ludo';
import type { UnoCard } from './uno';
import { chooseMonopolyBotAction, getMonopolyBotActor, getMonopolyBotDelay } from './monopolyBot';
import { MONOPOLY_BOARD, type MonopolyState } from './monopoly';

/**
 * One place for every bot decision. Bots only ever pick from actions the
 * ruleset accepts, so a bot can never stall a game with an illegal move.
 */

type Random = () => number;
type Ruleset = IGameRuleset<any, any>;
const COLORS = ['red', 'blue', 'green', 'yellow'] as const;

const isBot = (state: GameState, id: string | undefined) =>
  !!id && state.players.some(player => player.id === id && player.isBot);

const act = (botId: string, type: string, payload: Record<string, any> = {}): GameAction =>
  ({ type, playerId: botId, payload, timestamp: Date.now() });

const isValid = (ruleset: Ruleset, state: GameState, action: GameAction) => {
  try {
    return ruleset.processAction(state, action).isValid;
  } catch {
    return false;
  }
};

/* ---------------------------------- UNO ---------------------------------- */

/** A player who is down to one card and never called UNO. */
function unoVulnerable(state: GameState): string | undefined {
  const { hands = {}, unoDeclared = {}, rankings = [] } = state.gameSpecificState;
  return state.turnOrder.find(id => !rankings.includes(id) && hands[id]?.length === 1 && !unoDeclared[id]);
}

function unoNextPlayer(state: GameState): string | undefined {
  const { direction = 1, rankings = [] } = state.gameSpecificState;
  const order = state.turnOrder;
  for (let step = 1; step <= order.length; step++) {
    const id = order[(state.turnIndex + direction * step + order.length * step) % order.length];
    if (!rankings.includes(id)) return id;
  }
  return undefined;
}

function favouriteColor(hand: UnoCard[], random: Random): typeof COLORS[number] {
  const counts: Record<string, number> = {};
  for (const card of hand) if (card.color !== 'wild') counts[card.color] = (counts[card.color] ?? 0) + 1;
  const ranked = COLORS.map(color => [color, (counts[color] ?? 0) + random() * 0.5] as const).sort((a, b) => b[1] - a[1]);
  return ranked[0][0];
}

function unoCardScore(card: UnoCard, hand: UnoCard[], nextHandSize: number): number {
  const sameColor = hand.filter(other => other !== card && other.color === card.color).length;
  const threat = nextHandSize <= 2 ? 2 : nextHandSize <= 4 ? 1 : 0;
  switch (card.value) {
    case 'wildDraw4': return threat ? 30 : hand.length <= 2 ? 12 : -24;
    case 'wild': return hand.length <= 2 ? 10 : -16 + sameColor;
    case 'draw2': return 6 + threat * 10 + sameColor * 2;
    case 'skip':
    case 'reverse': return 4 + threat * 8 + sameColor * 2;
    default: return 6 + sameColor * 2.5 + Number(card.value) / 4; // shed high numbers first
  }
}

function chooseUnoAction(state: GameState, botId: string, ruleset: Ruleset, random: Random): GameAction | null {
  const data = state.gameSpecificState;
  const hand: UnoCard[] = data.hands?.[botId] ?? [];
  const target = unoVulnerable(state);

  // Late call after forgetting, or catching someone who forgot.
  if (target === botId) return act(botId, 'DECLARE_UNO');
  if (target) return act(botId, 'CHALLENGE_UNO', { targetPlayerId: target });
  if (state.activePlayerId !== botId) return null;

  // Most of the time a bot remembers to call UNO before its second-last card.
  if (hand.length === 2 && !data.unoDeclared?.[botId] && random() < 0.86) return act(botId, 'DECLARE_UNO');

  const nextId = unoNextPlayer(state);
  const nextHandSize = nextId ? data.hands?.[nextId]?.length ?? 7 : 7;
  const candidates: { indices: number[]; score: number }[] = [];
  const indices = state.subState === 'PLAY_OR_PASS' ? [hand.length - 1] : hand.map((_, index) => index);
  for (const index of indices) candidates.push({ indices: [index], score: unoCardScore(hand[index], hand, nextHandSize) });
  if (state.subState !== 'PLAY_OR_PASS' && data.rules?.cardDoubles !== false) {
    for (let a = 0; a < hand.length; a++) for (let b = a + 1; b < hand.length; b++) {
      if (hand[a].value !== hand[b].value || hand[a].color === 'wild') continue;
      candidates.push({ indices: [a, b], score: unoCardScore(hand[a], hand, nextHandSize) + unoCardScore(hand[b], hand, nextHandSize) + 4 });
    }
  }

  const legal = candidates
    .map(candidate => {
      const rest = hand.filter((_, index) => !candidate.indices.includes(index));
      const payload = candidate.indices.length === 2
        ? { cardIndices: candidate.indices, selectedColor: favouriteColor(rest, random) }
        : { cardIndex: candidate.indices[0], selectedColor: favouriteColor(rest, random) };
      return { ...candidate, action: act(botId, 'PLAY_CARD', payload), score: candidate.score + random() * 3 };
    })
    .filter(candidate => isValid(ruleset, state, candidate.action))
    .sort((a, b) => b.score - a.score);

  // A freshly drawn +4 is worth keeping for later; otherwise play the best card.
  const best = legal[0];
  if (!best) return act(botId, 'DRAW_CARD');
  if (state.subState === 'PLAY_OR_PASS' && best.score < -10) return act(botId, 'DRAW_CARD');
  return best.action;
}

/* ---------------------------------- Ludo --------------------------------- */

function ludoGeometry(state: GameState) {
  const maxPlayers = state.gameSpecificState.maxPlayers || 4;
  const trackLength = maxPlayers === 6 ? 78 : 52;
  return { maxPlayers, trackLength, home: trackLength + 5 };
}

/** How many opponents could land on `cell` with one roll. */
function ludoThreat(state: GameState, botId: string, cell: number): number {
  const { maxPlayers, trackLength } = ludoGeometry(state);
  if (cell < 0 || cell >= trackLength || isLudoSafeTrackPosition(cell, maxPlayers)) return 0;
  let threats = 0;
  for (const [id, tokens] of Object.entries(state.gameSpecificState.tokens as Record<string, number[]>)) {
    if (id === botId) continue;
    for (const position of tokens) {
      if (position < 0 || position >= trackLength) continue;
      const gap = (cell - position + trackLength) % trackLength;
      if (gap >= 1 && gap <= 6) threats++;
    }
  }
  return threats;
}

function chooseLudoAction(state: GameState, botId: string, ruleset: Ruleset, random: Random): GameAction | null {
  if (state.activePlayerId !== botId) return null;
  if (state.subState === 'WAITING_FOR_ROLL') return act(botId, 'ROLL_DICE');
  if (state.subState !== 'WAITING_FOR_TOKEN_MOVE') return null;

  const { trackLength, home } = ludoGeometry(state);
  const before: number[] = state.gameSpecificState.tokens[botId];
  let best: { action: GameAction; score: number } | null = null;
  for (let tokenIndex = 0; tokenIndex < before.length; tokenIndex++) {
    const action = act(botId, 'MOVE_TOKEN', { tokenIndex });
    let result;
    try { result = ruleset.processAction(state, action); } catch { continue; }
    if (!result.isValid || !result.newState) continue;
    const from = before[tokenIndex];
    const to: number = result.newState.gameSpecificState.tokens[botId][tokenIndex];
    let score = random() * 4;
    if (result.events.some((event: GameEvent) => event.type === 'TOKEN_CAPTURED')) score += 60;
    if (to >= home) score += 45;
    else if (to >= trackLength) score += 22; // into the home stretch: untouchable
    if (from < 0) score += 30;
    score += ludoThreat(state, botId, from) * 18; // escape danger
    score -= ludoThreat(result.newState, botId, to) * 16; // don't park next to a hunter
    score += Math.max(0, to) / 20; // otherwise, advance the leader a little more
    if (!best || score > best.score) best = { action, score };
  }
  return best?.action ?? null;
}

/* ------------------------------ Router + pacing ----------------------------- */

/** The bot that should act next, including out-of-turn moves (auctions, trades, UNO calls). */
export function getBotActor(state: GameState): string {
  if (state.status === 'GAME_OVER') return '';
  if (state.gameType === 'MONOPOLY') return getMonopolyBotActor(state);
  if (state.gameType === 'UNO') {
    const target = unoVulnerable(state);
    if (target && isBot(state, target)) return target;
    if (target) {
      const active = isBot(state, state.activePlayerId) ? state.activePlayerId : '';
      const challenger = active || state.turnOrder.find(id => id !== target && isBot(state, id)
        && !(state.gameSpecificState.rankings ?? []).includes(id));
      if (challenger) return challenger;
    }
  }
  return isBot(state, state.activePlayerId) ? state.activePlayerId : '';
}

export function chooseBotAction(state: GameState, botId: string, ruleset: Ruleset, random: Random = Math.random): GameAction | null {
  let action: GameAction | null = null;
  if (state.gameType === 'MONOPOLY') action = chooseMonopolyBotAction(state as MonopolyState, botId, random);
  else if (state.gameType === 'UNO') action = chooseUnoAction(state, botId, ruleset, random);
  else if (state.gameType === 'LUDO') action = chooseLudoAction(state, botId, ruleset, random);
  else if (state.activePlayerId === botId) {
    action = act(botId, state.subState === 'WAITING_FOR_TURN_END' ? 'END_TURN' : 'ROLL_DICE');
  }
  if (action && isValid(ruleset, state, action)) return action;
  return fallbackAction(state, botId, ruleset);
}

/** The safest legal move for a seat: used when a bot's plan fails and when a human's turn timer runs out. */
export function fallbackAction(state: GameState, playerId: string, ruleset: Ruleset): GameAction | null {
  const tries: GameAction[] = [];
  const add = (type: string, payload: Record<string, any> = {}) => tries.push(act(playerId, type, payload));
  if (state.gameType === 'MONOPOLY') {
    const data = state.gameSpecificState;
    if (data.activeTrade?.receiverId === playerId) add('REJECT_TRADE');
    if (state.subState === 'AUCTION') add('FOLD');
    if (state.subState === 'DEBT_OR_BANKRUPT') {
      for (const [index, property] of Object.entries<any>(data.properties ?? {})) {
        if (property.ownerId !== playerId) continue;
        if (property.houses > 0) add('SELL_HOUSE', { spaceIndex: Number(index) });
      }
      for (const [index, property] of Object.entries<any>(data.properties ?? {})) {
        if (property.ownerId === playerId && !property.mortgaged) add(data.config?.mortgage !== false ? 'MORTGAGE' : 'SELL_PROPERTY', { spaceIndex: Number(index) });
      }
      add('DECLARE_BANKRUPTCY');
    }
    if (state.subState === 'WAITING_FOR_JAIL_DECISION') add('ROLL_DICE');
    add('ROLL_DICE');
    add('END_TURN');
  } else if (state.gameType === 'UNO') {
    add('DRAW_CARD');
  } else if (state.gameType === 'LUDO') {
    add('ROLL_DICE');
    for (let tokenIndex = 0; tokenIndex < 4; tokenIndex++) add('MOVE_TOKEN', { tokenIndex });
  } else {
    add('ROLL_DICE');
    add('END_TURN');
  }
  return tries.find(action => isValid(ruleset, state, action)) ?? null;
}

/**
 * Human-feeling pauses: quick for obvious moves, longer when there is a real
 * choice, and always long enough for the previous dice or card to land.
 */
export function getBotDelay(state: GameState, botId: string, previous: GameAction | undefined, random: Random = Math.random, speed?: string): number {
  if (state.gameType === 'MONOPOLY') return getMonopolyBotDelay(state, random, previous);
  const fast = (speed ?? state.gameSpecificState.config?.botSpeed) === 'fast';
  const scale = fast ? 0.6 : 1;
  if (state.gameType === 'UNO') {
    const target = unoVulnerable(state);
    if (target === botId) return (1600 + random() * 1800) * scale; // "oh wait, UNO!"
    if (target) return (2600 + random() * 2200) * scale; // give the human a fair chance to call it
    const handSize = state.gameSpecificState.hands?.[botId]?.length ?? 7;
    return (1000 + Math.min(handSize, 10) * 90 + random() * 1200) * scale;
  }
  const rolled = previous?.type === 'ROLL_DICE';
  if (state.gameType === 'LUDO') {
    if (state.subState === 'WAITING_FOR_TOKEN_MOVE') return (rolled ? 1250 : 600) + random() * 900 * scale;
    return (previous?.type === 'MOVE_TOKEN' ? 1100 : 700) + random() * 700 * scale;
  }
  // Snakes & Ladders: wait for the climb or the slide to finish before ending the turn.
  if (state.subState === 'WAITING_FOR_TURN_END') return 900 + random() * 500 * scale;
  return (rolled ? 1500 : 900) + random() * 800 * scale;
}

/* ---------------------------------- Chatter -------------------------------- */

const LINES: Record<string, string[]> = {
  capturedSomeone: ['Sorry, not sorry.', 'Back to base you go.', 'Had to do it.', 'Nothing personal.'],
  gotCaptured: ['Hey! I was almost there.', 'Rude.', "I'll remember that.", 'Okay, that hurt.'],
  unoHitMe: ['Seriously?', 'Of course it was a +4.', 'Wow. Okay.', 'Saving that one for later.'],
  caughtUno: ['Caught you. Draw two!', "Didn't hear an UNO there.", 'Gotcha.'],
  gotCaughtUno: ['Ugh, I was about to say it.', 'Fine, fine.'],
  completedSet: ['Full set. Houses incoming.', 'That set is mine now.', 'Finally!'],
  tradeAccepted: ['Pleasure doing business.', 'Deal.', 'Fair enough, deal.'],
  tradeRejected: ['Not for that price.', 'Nice try.', "I'll pass on that one.", 'Make it worth my while.'],
  bigRent: ['Ouch, my wallet.', 'That street is a trap.', 'Expensive stop.'],
  snake: ['Not the snake again.', 'So close…', 'Down I go.'],
  ladder: ['Going up!', 'Shortcut!', 'Thank you, ladder.'],
  won: ['gg everyone!', 'Good game, that was fun.', 'gg, rematch?'],
};

const lastChat = new Map<string, number>();

/** Occasionally react in chat like a person would. Returns at most one line. */
export function botChatterFor(state: GameState, events: GameEvent[], now: number, random: Random = Math.random): { botId: string; text: string } | null {
  const bots = new Set(state.players.filter(player => player.isBot).map(player => player.id));
  if (!bots.size) return null;
  const pick = (key: string) => LINES[key][Math.floor(random() * LINES[key].length)];
  const candidates: { botId: string; key: string; chance: number }[] = [];
  for (const event of events) {
    const payload = event.payload ?? {};
    switch (event.type) {
      case 'TOKEN_CAPTURED':
        if (bots.has(payload.capturedBy)) candidates.push({ botId: payload.capturedBy, key: 'capturedSomeone', chance: 0.35 });
        if (event.playerId && bots.has(event.playerId)) candidates.push({ botId: event.playerId, key: 'gotCaptured', chance: 0.45 });
        break;
      case 'UNO_CHALLENGE_SUCCESS':
        if (bots.has(payload.challenger ?? event.playerId)) candidates.push({ botId: payload.challenger ?? event.playerId, key: 'caughtUno', chance: 0.6 });
        if (bots.has(payload.target)) candidates.push({ botId: payload.target, key: 'gotCaughtUno', chance: 0.5 });
        break;
      case 'CARDS_DRAWN':
        if (payload.wasPenalty && payload.count >= 4 && event.playerId && bots.has(event.playerId)) candidates.push({ botId: event.playerId, key: 'unoHitMe', chance: 0.4 });
        break;
      case 'TRADE_ACCEPTED':
        if (event.playerId && bots.has(event.playerId)) candidates.push({ botId: event.playerId, key: 'tradeAccepted', chance: 0.55 });
        break;
      case 'TRADE_REJECTED':
        if (event.playerId && bots.has(event.playerId) && event.playerId === payload.receiverId) candidates.push({ botId: event.playerId, key: 'tradeRejected', chance: 0.5 });
        break;
      case 'PROPERTY_BOUGHT':
      case 'AUCTION_RESOLVED': {
        const index = payload.spaceIndex ?? payload.propertyIndex;
        const group = typeof index === 'number' ? MONOPOLY_BOARD[index]?.group : undefined;
        const props = state.gameSpecificState.properties ?? {};
        if (group && event.playerId && bots.has(event.playerId) && MONOPOLY_BOARD.every((space, i) => space.group !== group || props[i]?.ownerId === event.playerId)) {
          candidates.push({ botId: event.playerId, key: 'completedSet', chance: 0.6 });
        }
        break;
      }
      case 'RENT_PAID':
        if (event.playerId && bots.has(event.playerId) && (payload.rent ?? payload.amount ?? 0) >= 300) candidates.push({ botId: event.playerId, key: 'bigRent', chance: 0.4 });
        break;
      case 'SLIDE_SNAKE':
      case 'SNAKE':
        if (event.playerId && bots.has(event.playerId)) candidates.push({ botId: event.playerId, key: 'snake', chance: 0.3 });
        break;
      case 'CLIMB_LADDER':
      case 'LADDER':
        if (event.playerId && bots.has(event.playerId)) candidates.push({ botId: event.playerId, key: 'ladder', chance: 0.25 });
        break;
    }
  }
  if (state.status === 'GAME_OVER' && state.winnerId && bots.has(state.winnerId)) candidates.push({ botId: state.winnerId, key: 'won', chance: 0.8 });

  for (const candidate of candidates) {
    const key = `${state.gameId}:${candidate.botId}`;
    if (now - (lastChat.get(key) ?? 0) < 25_000) continue; // nobody likes a chatterbox
    if (random() >= candidate.chance) continue;
    lastChat.set(key, now);
    return { botId: candidate.botId, text: pick(candidate.key) };
  }
  return null;
}

const REPLIES = {
  thanks: ['Thanks!', 'Appreciate it.', 'Same to you.'],
  greeting: ['gl hf!', 'Good luck, have fun.', 'Hey! Good luck.'],
  gg: ['gg!', 'gg, that was fun.', 'gg wp'],
  mention: ['Haha.', "We'll see about that.", 'Your move.', 'Focus on your own board.', 'Bold talk.', '👀'],
};

/**
 * Sometimes answer a person in chat: when a bot is named, or for the usual
 * table talk (gl, gg, thanks). Returns at most one reply.
 */
export function botReplyTo(text: string, bots: { id: string; name: string }[], random: Random = Math.random): { botId: string; text: string } | null {
  if (!bots.length) return null;
  const lower = text.toLowerCase();
  const pick = (lines: string[]) => lines[Math.floor(random() * lines.length)];
  const words = new Set(lower.split(/[^a-z0-9]+/).filter(Boolean));
  const named = bots.find(bot => {
    const short = bot.name.replace(/^bot\s+/i, '').toLowerCase();
    return short.length > 1 && words.has(short);
  });
  const anyBot = () => bots[Math.floor(random() * bots.length)];
  if (/\bgg\b|good game/.test(lower)) return random() < 0.7 ? { botId: (named ?? anyBot()).id, text: pick(REPLIES.gg) } : null;
  if (/\b(gl|good luck|glhf|hf)\b/.test(lower)) return random() < 0.6 ? { botId: (named ?? anyBot()).id, text: pick(REPLIES.greeting) } : null;
  if (named && /\b(thanks|thank you|ty|good trade|nice)\b/.test(lower)) return random() < 0.75 ? { botId: named.id, text: pick(REPLIES.thanks) } : null;
  if (named) return random() < 0.55 ? { botId: named.id, text: pick(REPLIES.mention) } : null;
  return null;
}
