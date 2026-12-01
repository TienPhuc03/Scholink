FROM node:24-bookworm-slim AS base
RUN npm install --global pnpm@11.5.1
WORKDIR /app
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml .npmrc ./

FROM base AS build
RUN pnpm install --frozen-lockfile
COPY nest-cli.json tsconfig*.json ./
COPY apps ./apps
COPY libs ./libs
COPY proto ./proto
RUN pnpm run build:all

FROM base AS dependencies
RUN pnpm install --frozen-lockfile --prod

FROM node:24-bookworm-slim
WORKDIR /app
ENV NODE_ENV=production
COPY --from=dependencies /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY --from=build /app/proto ./proto
COPY --from=build /app/libs/shared/src/protos ./libs/shared/src/protos
USER node
CMD ["node", "dist/apps/gateway/apps/gateway/src/main.js"]
