import { createServer } from "node:http";
import { createStore } from "./store";
import { multiplayer } from "./runtime";
import { health } from "./health";
const url = process.env["SUPABASE_URL"];
const key = process.env["SUPABASE_SERVICE_ROLE_KEY"];
const origins = (process.env["YAARZO_ALLOWED_ORIGINS"] ?? "")
  .split(",")
  .map((value) => value.trim())
  .filter(Boolean);
if (!url || !key || !origins.length)
  throw Error("Configure the existing Yaarzo Supabase connection and allowed origins");
const store = createStore(url, key);
const server = createServer(health);
const sockets = multiplayer(
  server,
  store,
  {
    async verify(token) {
      const { data, error } = await store.db.auth.getUser(token);
      if (error || !data.user) throw Error("Invalid Yaarzo session");
      const profile = await store.db
        .from("profiles")
        .select("display_name")
        .eq("id", data.user.id)
        .single();
      if (profile.error) throw Error("Yaarzo profile unavailable");
      return {
        id: data.user.id,
        name: profile.data.display_name ?? "Yaarzo member",
        ready: false,
        isBot: false,
      };
    },
    async friends(actor, target) {
      const { data, error } = await store.db
        .from("social_friendships")
        .select("requester_id")
        .eq("status", "accepted")
        .or(
          `and(requester_id.eq.${actor},recipient_id.eq.${target}),and(requester_id.eq.${target},recipient_id.eq.${actor})`,
        )
        .limit(1);
      return !error && !!data?.length;
    },
  },
  origins,
);
server.listen(Number(process.env["PORT"] ?? 3001), "0.0.0.0");

for (const signal of ["SIGTERM", "SIGINT"] as const)
  process.once(signal, () => {
    void sockets.close().then(() => server.close());
  });
