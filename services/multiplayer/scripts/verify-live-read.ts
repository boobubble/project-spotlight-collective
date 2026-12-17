// Read-only provider check. Never creates accounts, matches, results or sessions.
export {};
const url = process.env["SUPABASE_URL"];
const service = process.env["SUPABASE_SERVICE_ROLE_KEY"];
const publishable =
  process.env["SUPABASE_PUBLISHABLE_KEY"] ?? process.env["VITE_SUPABASE_PUBLISHABLE_KEY"];
if (!url || !service || !publishable) throw Error("Existing Yaarzo credentials unavailable");
for (const table of [
  "yaarzo_game_rooms",
  "yaarzo_game_commands",
  "yaarzo_game_results",
  "yaarzo_game_transports",
]) {
  const res = await fetch(`${url}/rest/v1/${table}?select=created_at&limit=1`, {
    headers: { apikey: service, Authorization: `Bearer ${service}` },
  });
  if (!res.ok) throw Error(`Service cannot read ${table}: ${res.status}`);
  await res.arrayBuffer();
  const denied = await fetch(`${url}/rest/v1/${table}?select=created_at&limit=1`, {
    headers: { apikey: publishable },
  });
  if (denied.status !== 401 && denied.status !== 403)
    throw Error(`Anonymous read unexpectedly permitted: ${table}`);
  console.log(`PASS ${table}: service read succeeds; anonymous read refused`);
}
const denied = await fetch(`${url}/rest/v1/rpc/yaarzo_game_leaderboard`, {
  method: "POST",
  headers: { apikey: publishable, "Content-Type": "application/json" },
  body: JSON.stringify({ _game: null, _friends: false, _page: 0 }),
});
if (denied.status !== 401 && denied.status !== 403 && denied.status !== 404)
  throw Error("Anonymous leaderboard invocation unexpectedly permitted");
console.log("PASS anonymous leaderboard call refused; no live rows changed");

const privateRead = await fetch(`${url}/rest/v1/yaarzo_game_results?select=created_at&limit=1`, {
  headers: { apikey: service, Authorization: `Bearer ${service}`, "Accept-Profile": "private" },
});
if (privateRead.status !== 406)
  throw Error("Private helper schema is unexpectedly exposed through the API");
console.log("PASS private helper schema is not exposed by the live API");
