// A successful subscription alone does not prove database doorbell delivery.
// Keep the proven fallback until a validated persisted-message event arrives.
export function chatPollDelay(
  visible: boolean,
  failures: number,
  lastDoorbell: number,
  now: number,
) {
  const healthy = lastDoorbell > 0 && now - lastDoorbell < 60000;
  const base = !visible || healthy ? 15000 : 2500;
  return failures > 0 ? Math.min(30000, base * 2 ** failures) : base;
}

export const CHAT_RECONCILE_MS = 60000;
export const CHAT_RECEIPTS_MS = 10000;
export const CHAT_EVENT_BATCH_MS = 40;
