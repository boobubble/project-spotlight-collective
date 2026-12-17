# Build from the project root: docker build -f services/multiplayer/Dockerfile .
FROM oven/bun:1.3.5 AS build
WORKDIR /app
COPY services/multiplayer/package.json services/multiplayer/bun.lock ./services/multiplayer/
RUN cd services/multiplayer && bun install --frozen-lockfile
RUN ln -s /app/services/multiplayer/node_modules /app/node_modules
COPY services/multiplayer/src ./services/multiplayer/src
COPY services/multiplayer/scripts ./services/multiplayer/scripts
COPY services/multiplayer/tsconfig.json ./services/multiplayer/tsconfig.json
COPY src/lib/games/monopoly-board.ts ./src/lib/games/monopoly-board.ts
COPY src/lib/games/contracts.ts ./src/lib/games/contracts.ts
RUN cd services/multiplayer && bun run typecheck && bun build src/server.ts --target=bun --outfile=/app/server.js
FROM oven/bun:1.3.5-slim
WORKDIR /app
COPY --from=build --chown=bun:bun /app/server.js ./server.js
USER bun
ENV PORT=3001
EXPOSE 3001
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD bun -e 'fetch("http://127.0.0.1:"+(process.env.PORT||3001)+"/health").then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))'
CMD ["bun", "server.js"]
