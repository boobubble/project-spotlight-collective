// Realtime is a doorbell, never an authorization or message-data source.
// Only approved V5 envelopes trigger an authorized server refresh.
export function isChatDoorbell(
  event: "message" | "reaction" | "dm_unread",
  payload: unknown,
): boolean {
  if (typeof payload !== "object" || payload === null) return false;
  const p = payload as Record<string, unknown>;
  const uuid = (v: unknown) =>
    typeof v === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
  if (event === "reaction") return uuid(p["message_id"]);
  if (event === "dm_unread") return uuid(p["conversation_id"]) && typeof p["seq"] === "number";
  return (
    uuid(p["id"]) && typeof p["seq"] === "number" && ["insert", "update"].includes(String(p["op"]))
  );
}
