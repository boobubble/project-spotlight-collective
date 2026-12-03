// Client-safe: merges fetched/sent messages into the visible list without duplicates.
export type Mergeable = {
  id: string;
  seq: number;
  clientMessageId: string;
  senderUserId?: string | null;
  senderGuestId?: string | null;
};

export function mergeMessages<T extends Mergeable>(current: T[], incoming: T[]): T[] {
  if (!incoming.length) return current;
  const byId = new Map<string, T>();
  const byRetry = new Map<string, string>();
  const retryKey = (m: T) => JSON.stringify([m.senderUserId, m.senderGuestId, m.clientMessageId]);
  for (const m of current) {
    byId.set(m.id, m);
    byRetry.set(retryKey(m), m.id);
  }
  for (const m of incoming) {
    // A server copy replaces the optimistic copy that shares its client id.
    const retry = retryKey(m);
    const previous = byRetry.get(retry);
    if (previous && previous !== m.id) byId.delete(previous);
    byRetry.set(retry, m.id);
    byId.set(m.id, m);
  }
  return [...byId.values()].sort((a, b) => a.seq - b.seq);
}

export function nextPollDelay(visible: boolean, failures: number): number {
  const base = visible ? 2500 : 15000;
  return failures > 0 ? Math.min(30000, base * 2 ** failures) : base;
}
