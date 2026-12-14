# One image per app: docker build --build-arg APP=web|profil|admin
FROM node:22-bookworm-slim AS deps
RUN npm install -g pnpm@10.32.1
WORKDIR /repo
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY apps/web/package.json apps/web/
COPY apps/profil/package.json apps/profil/
COPY apps/admin/package.json apps/admin/
COPY packages/shared-content/package.json packages/shared-content/
RUN pnpm install --frozen-lockfile

FROM deps AS app
ARG APP
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
# Changes whenever the environment file does, so the build below is not
# served from cache with stale values.
ARG ENV_SUM
# The app's environment is needed while building (public values are inlined
# and static pages read the CMS). It is mounted for this step only and is
# not stored in the image.
RUN --mount=type=secret,id=buildenv,target=/repo/apps/${APP}/.env.production.local,required=true \
    echo "environment ${ENV_SUM}" \
    && pnpm --filter "mastersteelhouse-${APP}" build \
    && chown -R node:node "/repo/apps/${APP}/.next"

ENV NODE_ENV=production
WORKDIR /repo/apps/${APP}
USER node
EXPOSE 3000
CMD ["node_modules/.bin/next", "start", "-H", "0.0.0.0", "-p", "3000"]
