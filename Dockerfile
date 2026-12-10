FROM node:22-alpine AS build
WORKDIR /app
# Accept the repository root or one enclosing project directory.
# Render must still include the actual extracted source in its build context.
COPY . /build-context/
RUN set -eu; \
    is_project() { [ -f "$1/package.json" ] && [ -f "$1/package-lock.json" ] && [ -d "$1/src" ] && [ -d "$1/server" ] && [ -f "$1/index.html" ] && [ -f "$1/build/verifyDist.js" ]; }; \
    project=""; \
    if is_project /build-context; then project=/build-context; else \
      for candidate in /build-context/*/; do \
        if is_project "$candidate"; then \
          if [ -n "$project" ]; then echo "ERROR: Multiple project directories. Set Render build context to the intended project." >&2; exit 1; fi; \
          project="$candidate"; \
        fi; \
      done; \
    fi; \
    if [ -z "$project" ]; then echo "ERROR: Project files missing. Extract the full ZIP into GitHub and check Render build context and .dockerignore." >&2; exit 1; fi; \
    echo "Using project directory: $project"; \
    cp -a "$project"/. /app/; \
    rm -rf /app/node_modules /app/dist /app/.git; \
    rm -f /app/.env /app/.env.* /app/RENDER_ENV_GOTRIVA.env
RUN npm ci --include=dev
RUN apk add --no-cache unzip
# v479 Zain's room art (rendered stills, 2.3 MB) is fetched at build time and checked by its SHA-256.
# If it cannot be fetched, the build still succeeds and the Zain page uses the drawn room instead.
ARG ZAIN_ART_URL=https://d2ol7oe51mr4n9.cloudfront.net/user_3LuL0vLz3k9j56E7I6SXsONCSsn/452e47e6-1cd8-4552-93f0-fd60a8190b0f.zip
ARG ZAIN_ART_SHA256=90d401371ace6ed1671ecec8442a4818a88bde00461231919a7482dad2258f1c
RUN (wget -q -O /tmp/zain.zip "$ZAIN_ART_URL" && echo "$ZAIN_ART_SHA256  /tmp/zain.zip" | sha256sum -c - && mkdir -p /app/public/zain && unzip -q -o /tmp/zain.zip -d /app/public/zain && rm /tmp/zain.zip) || echo "zain art not installed: the drawn room will be used"
# Public Firebase web settings are baked into the site at build time (they are not secrets).
ARG VITE_FIREBASE_API_KEY
ARG VITE_FIREBASE_AUTH_DOMAIN
ARG VITE_FIREBASE_PROJECT_ID
ARG VITE_FIREBASE_APP_ID
ARG VITE_AUTH_GOOGLE_ENABLED
ARG VITE_AUTH_APPLE_ENABLED
# v350: public site settings from Render (not secrets) must be build args too, or the site never sees them.
ARG VITE_ADMIN_EMAILS
ARG VITE_CONTACT_EMAIL
ARG VITE_BUSINESS_NAME
ARG VITE_PAY_LINK_MONTHLY
ARG VITE_PAY_LINK_3M
ARG VITE_PAY_LINK_6M
ARG VITE_PAY_LINK_12M
ARG VITE_PAY_LINK_CHANNEL
ARG VITE_PAY_LINK_APEX
ARG VITE_PAY_LINK_MAX
ARG VITE_PAY_LINK_PRIME
ARG VITE_PAY_LINK_SIGNALS_25
ARG VITE_PAY_LINK_SIGNALS_50
ARG VITE_PAY_LINK_SIGNALS_100
ARG VITE_AI_API_URL
ARG VITE_AI_HEALTH_URL
ARG VITE_BINANCE_BASE_URL
ARG VITE_BINANCE_FUTURES_URL
ARG VITE_BINANCE_WS_URL
ARG VITE_BUSINESS_ADDRESS
ARG VITE_BUSINESS_COUNTRY
ARG VITE_DEFAULT_PLAN
ARG VITE_ENFORCE_PLANS
ARG VITE_MARKET_MODE
ARG VITE_MARKET_REFRESH_SECONDS
ARG VITE_MARKET_STREAMING
ARG VITE_REFUND_DAYS
ARG VITE_TD_SYMBOL_SPX500
ARG VITE_TD_SYMBOL_US100
ARG VITE_TD_SYMBOL_US30
ARG VITE_TWELVEDATA_BASE_URL
RUN npm run build
FROM node:22-alpine
WORKDIR /app
COPY --from=build /app/dist ./dist
COPY --from=build /app/src ./src
COPY --from=build /app/server ./server
COPY --from=build /app/package.json ./package.json
RUN mkdir -p /app/server-data && chown -R node:node /app/server-data
# v275: start as root only until server/dropPrivileges.js hands the data folders (even a root-owned Render disk) to "node", then run as "node"
ENV RUN_AS_USER=node
ENV NODE_ENV=production SERVER_PORT=8787
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1:8787/api/health || exit 1
CMD ["node","server/index.js","--serve-dist"]
