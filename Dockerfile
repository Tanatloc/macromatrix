# MacroMatrix zelf hosten: de webapp en de server in één container. Zie "Host it yourself" in README.md.
#   docker compose up -d        en open http://<deze machine>:8790

# ── 1. De webapp bouwen (Flutter) ──
FROM debian:bookworm-slim AS web
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*
ARG FLUTTER_VERSION=3.47.7
RUN git clone --depth 1 --branch ${FLUTTER_VERSION} https://github.com/flutter/flutter.git /opt/flutter
ENV PATH=/opt/flutter/bin:$PATH
RUN flutter config --no-analytics --no-cli-animations >/dev/null && flutter precache --web
WORKDIR /src
COPY pubspec.yaml pubspec.lock analysis_options.yaml ./
RUN flutter pub get
COPY assets assets
COPY web web
COPY lib lib
# SELF_HOSTED: de app praat alleen met deze server en kent geen cloud, geen AI en geen online productzoeker.
# De voedingsdatabase ook gecomprimeerd (46 MB wordt ± 7 MB): de browser haalt die eerst.
RUN flutter build web --release --no-web-resources-cdn --base-href / --dart-define=SELF_HOSTED=true \
 && gzip -9 -n -k build/web/assets/assets/db/foods.db

# ── 2. De server (Node + SQLite) ──
FROM node:24-slim
WORKDIR /srv
COPY server/package.json server/package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund && npm cache clean --force
COPY server/src src
COPY server/migrations migrations
COPY server/selfhost selfhost
COPY --from=web /src/build/web web
ENV NODE_ENV=production MM_DATA=/data MM_WEB=/srv/web MM_PORT=8790
RUN mkdir -p /data && chown node:node /data
USER node
VOLUME /data
EXPOSE 8790
HEALTHCHECK --interval=1m --timeout=5s CMD node -e "fetch('http://127.0.0.1:8790/health').then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"
CMD ["node", "selfhost/run.mjs"]
