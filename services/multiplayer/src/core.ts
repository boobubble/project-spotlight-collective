import { randomUUID, randomBytes, createHash } from 'node:crypto';
import { GameEngineManager, type GameState, type IPlayer } from './engine/interfaces';
import { LudoRuleset } from './engine/ludo';
import { UnoRuleset } from './engine/uno';
import { MonopolyRuleset } from './engine/monopoly';
import { SnakesLaddersRuleset } from './engine/snakesLadders';
import { assignLudoSeatColors } from './engine/ludoPalette';
export const GAME_TYPES = ['LUDO','UNO','MONOPOLY','SNAKES_LADDERS'] as const;
export type GameType = typeof GAME_TYPES[number];
export type Player = IPlayer & { avatarUrl?: string; ready: boolean };
export type Room = { id: string; version: number; hostId: string; gameType: GameType; private: boolean; maxPlayers: number; status: 'LOBBY'|'PLAYING'|'ENDED'; players: Player[]; state: GameState|null; matchId: string|null; startedAt: string|null; invites: Record<string,{target: string|null; expires: number}>; };
export function rulesFor(type: GameType) { return type==='LUDO'?new LudoRuleset():type==='UNO'?new UnoRuleset():type==='MONOPOLY'?new MonopolyRuleset():new SnakesLaddersRuleset(); }
export function digest(value: string) { return createHash('sha256').update(value).digest('hex'); }
export function createRoom(host: Player,type: GameType,isPrivate: boolean,maxPlayers: number): Room {
 if(!GAME_TYPES.includes(type)) throw Error('Invalid game');
 if(maxPlayers<2||maxPlayers>6||!Number.isInteger(maxPlayers)||(type==='LUDO'&&![2,4,6].includes(maxPlayers)))throw Error('Invalid player limit');
 return {id:randomUUID(),version:0,hostId:host.id,gameType:type,private:isPrivate,maxPlayers,status:'LOBBY',players:[{...host,ready:true}],state:null,matchId:null,startedAt:null,invites:{}};
}
export function createInvite(room: Room,actor: string,target: string|null) {
 if(actor!==room.hostId)throw Error('Only the host can invite');
 const token=randomBytes(32).toString('hex'); room.invites[digest(token)]={target,expires:Date.now()+86400000}; return token;
}
export function joinRoom(room: Room,player: Player,token?: string) {
 if(room.players.some(p=>p.id===player.id))return;
 if(room.status!=='LOBBY')throw Error('Match already started');
 if(room.players.length>=room.maxPlayers)throw Error('Room is full');
 if(room.private){const invitation=token?room.invites[digest(token)]:null;if(!invitation||invitation.expires<Date.now()||(invitation.target&&invitation.target!==player.id))throw Error('A valid invitation is required');delete room.invites[digest(token!)];}
 room.players.push({...player,ready:false});
}
export function member(room: Room,actor: string) { const p=room.players.find(p=>p.id===actor&&!p.isBot);if(!p)throw Error('Not a room member');return p; }
export function start(room: Room,actor: string,bots: number) {
 member(room,actor);if(room.hostId!==actor||room.status!=='LOBBY')throw Error('Only the lobby host can start');
 if(!Number.isInteger(bots)||bots<0||room.players.length+bots>room.maxPlayers)throw Error('Invalid bot count');
 if(room.players.some(p=>!p.ready))throw Error('Players must be ready');
 for(let i=0;i<bots;i++)room.players.push({id:`bot-${randomUUID()}`,name:`Bot ${i+1}`,isBot:true,ready:true});
 if(room.players.length<2)throw Error('At least two players required');
 if(room.gameType==='LUDO')room.players=assignLudoSeatColors(room.players,room.maxPlayers);
 const engine=new GameEngineManager(rulesFor(room.gameType));
 room.matchId=randomUUID();room.startedAt=new Date().toISOString();
 const seed=randomBytes(4).readUInt32BE();
 engine.initGame(room.players,{gameId:room.matchId,maxPlayers:room.maxPlayers},seed);
 room.state=engine.getCurrentState();room.status='PLAYING';
}
export function act(room: Room,actor: string,type: string,payload: Record<string,unknown>,isBot=false) {
 if(!isBot)member(room,actor);else if(!room.players.some(p=>p.id===actor&&p.isBot))throw Error('Unknown bot');
 if(room.status!=='PLAYING'||!room.state)throw Error('Match is not active');
 const engine=new GameEngineManager(rulesFor(room.gameType));engine.setCurrentState(structuredClone(room.state));
 const result=engine.handleIncomingAction({playerId:actor,type,payload,timestamp:Date.now()});
 if(!result.isValid)throw Error(result.error??'Invalid action');
 const previousBankrupt=room.state.gameSpecificState['bankrupt']??{};
 room.state=engine.getCurrentState();
 if(room.gameType==='MONOPOLY'){const order:string[]=room.state.gameSpecificState['eliminationOrder']??[];for(const p of room.players){if(!previousBankrupt[p.id]&&room.state.gameSpecificState['bankrupt']?.[p.id])order.push(p.id);}room.state.gameSpecificState['eliminationOrder']=order;}
 if(room.state.status==='GAME_OVER')room.status='ENDED';
 return result.events;
}
export function view(room: Room,actor: string,connections: Set<string>=new Set()) {
 member(room,actor);
 const gameState=room.state?rulesFor(room.gameType).getPlayerState(structuredClone(room.state),actor):null;
 // RNG state is private even in otherwise-open games; never send future dice/card seed.
 if(gameState){delete gameState['rngState']; if(room.gameType==='MONOPOLY'){delete gameState['gameSpecificState']['chanceDeck'];delete gameState['gameSpecificState']['communityChestDeck'];}}
 return {id:room.id,version:room.version,hostId:room.hostId,gameType:room.gameType,private:room.private,maxPlayers:room.maxPlayers,status:room.status,matchId:room.matchId,players:room.players.map(p=>({...p,connected:p.isBot||connections.has(p.id)})),gameState:gameState?structuredClone(gameState):null,scoreboard:standings(room)};
}
export function standings(room: Room) {
 const s=room.state?.gameSpecificState??{};const finished: string[]=room.gameType==='MONOPOLY'&&room.status==='ENDED'?[room.state?.winnerId??'',...(s['eliminationOrder']??[]).slice().reverse()]:s['rankings']??[];
 const rows=room.players.map(p=>{let score=0;
 if(room.gameType==='SNAKES_LADDERS')score=s['positions']?.[p.id]??1;
 if(room.gameType==='LUDO'){const t:number[]=s['tokens']?.[p.id]??[];const home=(s['maxPlayers']===6?78:52)+5;score=t.reduce((sum,t)=>sum+(t<0?0:t>=home?home:t),0);}
 if(room.gameType==='UNO'){const hand=s['hands']?.[p.id];score=Array.isArray(hand)?hand.length:0;}
 if(room.gameType==='MONOPOLY')score=s['cash']?.[p.id]??0;
 return {id:p.id,name:p.name,score,finished:finished.indexOf(p.id),winner:room.state?.winnerId===p.id,isBot:p.isBot};});
 rows.sort((a,b)=>Number(b.winner)-Number(a.winner)||(a.finished>=0&&b.finished>=0?a.finished-b.finished:a.finished>=0?-1:b.finished>=0?1:0)||(room.gameType==='UNO'?a.score-b.score:b.score-a.score)||a.id.localeCompare(b.id));
 return rows.map((r,i)=>({...r,rank:i+1}));
}
export function results(room: Room) {
 if(room.status!=='ENDED'||!room.state||!room.matchId)throw Error('Match not complete');
 // Match statistics only: never award XP or a spendable currency.
 return standings(room).filter(p=>!p.isBot).map(p=>({user_id:p.id,placement:p.rank,score:p.score,outcome:room.state!.winnerId?(p.winner?'win':'loss'):'draw'}));
}
