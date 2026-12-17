import type { IncomingMessage, ServerResponse } from "node:http";
export function health(req: IncomingMessage, res: ServerResponse) {
  res.setHeader("Cache-Control", "no-store");
  res.setHeader("Content-Type", "application/json");
  if (req.method !== "GET" || req.url !== "/health") {
    res.writeHead(404);
    res.end('{"error":"not_found"}');
    return;
  }
  res.writeHead(200);
  res.end('{"service":"yaarzo-multiplayer","status":"ok"}');
}
