import { test, expect } from "bun:test";
import { createServer } from "node:http";
import { health } from "./health";
test("health is public, bounded and never reveals account/configuration data", async () => {
  const server = createServer(health);
  await new Promise<void>((r) => server.listen(0, "127.0.0.1", r));
  try {
    const port = (server.address() as { port: number }).port;
    const res = await fetch(`http://127.0.0.1:${port}/health`);
    expect(res.status).toBe(200);
    expect(res.headers.get("cache-control")).toBe("no-store");
    expect(await res.json()).toEqual({ service: "yaarzo-multiplayer", status: "ok" });
    const absent = await fetch(`http://127.0.0.1:${port}/private`);
    expect(absent.status).toBe(404);
  } finally {
    server.close();
  }
});
