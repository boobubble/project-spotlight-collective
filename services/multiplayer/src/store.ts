import { createClient } from '@supabase/supabase-js';
import type { Room } from './core';
import { results } from './core';
export function createStore(url: string,key: string) {
 const db=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 return {
  db,
  async claim(actor:string,transport:string){const {error}=await db.from('yaarzo_game_transports').upsert({user_id:actor,transport_id:transport});if(error)throw Error('Game persistence unavailable');},
  async current(actor:string,transport:string){const {data,error}=await db.from('yaarzo_game_transports').select('transport_id').eq('user_id',actor).single();return !error&&data?.transport_id===transport;},
  async load(id: string):Promise<Room>{const {data,error}=await db.from('yaarzo_game_rooms').select('snapshot').eq('id',id).single();if(error||!data)throw Error('Room unavailable');return data.snapshot;},
  async create(room: Room){const {error}=await db.from('yaarzo_game_rooms').insert({id:room.id,version:0,snapshot:room});if(error)throw Error('Game persistence is unavailable; review Proposal 12');},
  async commit(room: Room,expected: number,actor: string,requestId: string,transport: string) {
   const {data,error}=await db.rpc('yaarzo_game_commit',{_room:room.id,_version:expected,_actor:actor,_request:requestId,_transport:transport,_snapshot:room,_results:room.status==='ENDED'?results(room):[]});
   if(error)throw Error(error.message.includes('version_conflict')?'Room changed; refresh and retry':'Game update could not be saved');return data as Room;
  },
  async receipt(roomId:string,actor:string,request:string){const {data,error}=await db.from('yaarzo_game_commands').select('snapshot').eq('room_id',roomId).eq('actor_id',actor).eq('request_id',request).maybeSingle();if(error)throw Error('Game persistence unavailable');return data?.snapshot as Room|undefined;},
  async list(){const {data,error}=await db.from('yaarzo_game_rooms').select('snapshot').eq('snapshot->>private','false').eq('snapshot->>status','LOBBY').order('updated_at',{ascending:false}).limit(30);if(error)throw Error('Game rooms unavailable');return (data??[]).map(r=>r.snapshot as Room);}
 };
}
