// Client-safe: merges fetched/sent messages into the visible list without duplicates.
export type Mergeable = {
  id: string;
  seq: number;
  clientMessageId: string;
  senderUserId?: string | null;
  senderGuestId?: string | null;
};

export function mergeMessages<T extends Mergeable>(current: T[], incoming: T[]): T[] {
  const byId = new Map<string, T>();
  for (const m of current) byId.set(m.id, m);
  for (const m of incoming) {
    // A server copy replaces the optimistic copy that shares its client id.
    for (const [k, v] of byId)
      if (
        v.clientMessageId === m.clientMessageId &&
        v.senderUserId === m.senderUserId &&
        v.senderGuestId === m.senderGuestId &&
        k !== m.id
      )
        byId.delete(k);
    byId.set(m.id, m);
  }
  return [...byId.values()].sort((a, b) => a.seq - b.seq);
}

export function nextPollDelay(visible: boolean, failures: number): number {
  const base = visible ? 2500 : 15000;
  return failures > 0 ? Math.min(30000, base * 2 ** failures) : base;
}
