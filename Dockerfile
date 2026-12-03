# Base images are pinned by multi-arch index digest. To bump one:
#   crane digest node:<tag>        (then update both the tag and the digest)
# Node must satisfy astro's engines (>=22.23.4) and match .nvmrc.

# ---- base: node + the pnpm version pinned in package.json ("packageManager") ----
FROM node:26.13.1@sha256:f8e5d4bb28fa55c74f1345166a082a10b7c68f22304350c1ce0d18358ae94996 AS base

ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0

WORKDIR /blog

# pnpm-workspace.yaml (overrides, allowBuilds) and .npmrc change what a frozen install
# resolves, so they must be present for every install.
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml .npmrc ./

RUN corepack enable && corepack install

# ---- prod-deps: only what `node dist/server/entry.mjs` imports at runtime ----
FROM base AS prod-deps

RUN pnpm install --prod --frozen-lockfile --ignore-scripts

# ---- builder: full install + astro build ----
FROM base AS builder

RUN pnpm install --frozen-lockfile --ignore-scripts

COPY . .

ARG PUBLIC_REMARK_URL=https://remark.apinant.dev
ARG PUBLIC_TURNSTILE_KEY=0x4AAAAAAAPw32CkVrP409aE
ARG PUBLIC_TURNSTILE_HANDLE_API=https://listmonk.apinant.dev/api/subscribe
ENV PUBLIC_REMARK_URL=$PUBLIC_REMARK_URL
ENV PUBLIC_TURNSTILE_KEY=$PUBLIC_TURNSTILE_KEY
ENV PUBLIC_TURNSTILE_HANDLE_API=$PUBLIC_TURNSTILE_HANDLE_API

RUN pnpm run build

# ---- runtime: prod deps + dist, non-root ----
FROM node:26.13.1-slim@sha256:abe7e5a82b61a8ef67b315b85497c9e65173387ccf2f4a029248184b8e020be5 AS runtime

ARG USERNAME=blog
ARG USER_UID=1001
ARG USER_GID=$USER_UID

RUN groupadd --gid "$USER_GID" "$USERNAME" \
  && useradd --uid "$USER_UID" --gid "$USER_GID" -m "$USERNAME"

WORKDIR /blog

COPY --from=prod-deps /blog/node_modules ./node_modules
COPY --from=builder /blog/dist ./dist

USER $USERNAME

ENV HOST=0.0.0.0
ENV PORT=4321

EXPOSE 4321

CMD ["node", "/blog/dist/server/entry.mjs"]
