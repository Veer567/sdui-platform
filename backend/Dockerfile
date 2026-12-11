# Build context: repository root (see docker-compose.yml).
FROM node:24-alpine AS base
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
RUN corepack enable
WORKDIR /app
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml tsconfig.base.json ./
COPY contract/package.json contract/
COPY backend/package.json backend/
COPY cms/package.json cms/

FROM base AS build
RUN pnpm install --frozen-lockfile --filter @pulse/backend...
COPY backend backend
RUN pnpm --filter @pulse/backend build

FROM base AS prod-deps
RUN pnpm install --frozen-lockfile --prod --filter @pulse/backend...

# Runtime: distroless Node 24. No shell, no BusyBox, no package managers: only the
# node binary and its libraries. Runs as the non-root user (65532). App files stay
# root-owned, so the process cannot modify its own code. See docs/decisions/0005.
FROM gcr.io/distroless/nodejs24-debian12:nonroot AS runtime
ENV NODE_ENV=production
WORKDIR /app
COPY --from=prod-deps /app/node_modules node_modules
COPY --from=prod-deps /app/backend/node_modules backend/node_modules
COPY --from=build /app/backend/dist backend/dist
COPY backend/package.json backend/
WORKDIR /app/backend
EXPOSE 3000
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD ["/nodejs/bin/node", "-e", "fetch('http://127.0.0.1:'+(process.env.PORT||3000)+'/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"]
# The image's entrypoint is node.
CMD ["dist/main.js"]
