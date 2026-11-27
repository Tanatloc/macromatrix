// MacroMatrix zelf hosten: dezelfde server als op Cloudflare (src/), maar als gewoon Node-proces met een
// SQLite-bestand. Serveert ook de webapp (MM_WEB), zodat één container alles doet.
//
//   node selfhost/run.mjs          (Node 22.15 of nieuwer)
//
// Instellingen (omgevingsvariabelen, zie .env.example in de hoofdmap):
//   MM_DATA     map voor de databank, het geheim en de back-ups (standaard ./data)
//   MM_PORT     poort (standaard 8790)
//   MM_URL      het adres waarop je de server opent, bv. https://mm.example.org (standaard http://localhost:<poort>)
//   MM_SIGNUP   open (standaard) of closed: daarna kan niemand nog een account aanmaken
//   MM_WEB      map met de webapp (flutter build web); leeg = alleen de API
//   MM_TRUST_PROXY  1 achter een reverse proxy (Caddy, nginx): het IP-adres komt dan uit X-Forwarded-For
//   MM_BACKUPS  aantal dagelijkse back-ups dat bewaard blijft (standaard 14, 0 = geen)
import { registerHooks } from 'node:module';

// src/hub.js en src/internal.js importeren cloudflare:workers; hier niet nodig (live meldingen doet deze server zelf)
registerHooks({
  resolve: (spec, ctx, next) =>
    spec === 'cloudflare:workers'
      ? {
          url: 'data:text/javascript,export class DurableObject {} export class WorkerEntrypoint { constructor(ctx, env) { this.ctx = ctx; this.env = env; } }',
          shortCircuit: true,
        }
      : next(spec, ctx),
});

const { randomBytes } = await import('node:crypto');
const { createReadStream, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } = await import('node:fs');
const { createServer } = await import('node:http');
const { extname, join, normalize, resolve } = await import('node:path');
const { Readable } = await import('node:stream');
const { WebSocketServer } = await import('ws');
const { openD1 } = await import('./d1.mjs');
const worker = (await import('../src/index.js')).default;
const { checkTicket, clientId } = await import('../src/live.js');
const { cleanup } = await import('../src/cron.js');

const DATA = resolve(process.env.MM_DATA || './data');
const PORT = Number(process.env.MM_PORT || 8790);
const URL_ = (process.env.MM_URL || `http://localhost:${PORT}`).replace(/\/+$/, '');
const WEB = process.env.MM_WEB ? resolve(process.env.MM_WEB) : null;
const TRUST_PROXY = process.env.MM_TRUST_PROXY === '1';
const KEEP_BACKUPS = Number(process.env.MM_BACKUPS ?? 14);
mkdirSync(DATA, { recursive: true });

// Geheim voor sessies en tickets: één keer gemaakt en bewaard bij de gegevens
const secretFile = join(DATA, 'secret');
if (!existsSync(secretFile)) writeFileSync(secretFile, randomBytes(48).toString('base64url'), { mode: 0o600 });
const secret = readFileSync(secretFile, 'utf8').trim();

const { binding: DB, raw } = openD1(join(DATA, 'macromatrix.db'));

// ── Live meldingen: per gebruiker de open WebSockets (in plaats van de Durable Object UserHub) ──
const sockets = new Map(); // uid -> Set<{ ws, sid, client }>
const hub = (uid) => ({
  async notify(message, except = null) {
    const text = JSON.stringify(message);
    let n = 0;
    for (const c of sockets.get(uid) ?? []) {
      if (except && c.client === except) continue;
      try {
        c.ws.send(text);
        n++;
      } catch {}
    }
    return n;
  },
  async closeSession(sid) {
    for (const c of sockets.get(uid) ?? []) if (c.sid === sid) c.ws.close(4002, 'signed out');
  },
  async closeAll() {
    for (const c of sockets.get(uid) ?? []) c.ws.close(4001, 'account deleted');
  },
  async fetch() {
    return new Response('expected websocket', { status: 426 });
  },
});
const HUB = {
  jurisdiction() {
    throw new Error('geen jurisdictie');
  },
  idFromName: (uid) => uid,
  get: (uid) => hub(uid),
};

// ── Grove limieten per sleutel (zoals de ratelimit-bindings van Cloudflare), in het geheugen ──
function limiter(limit, periodMs) {
  const hits = new Map();
  setInterval(() => hits.clear(), periodMs).unref();
  return {
    async limit({ key }) {
      const n = (hits.get(key) ?? 0) + 1;
      hits.set(key, n);
      return { success: n <= limit };
    },
  };
}

const env = {
  DB,
  HUB,
  AUTH_LIMIT: limiter(300, 60_000),
  API_LIMIT: limiter(600, 60_000),
  BASE_URL: URL_,
  BETTER_AUTH_SECRET: secret,
  EXTRA_ORIGINS: process.env.MM_EXTRA_ORIGINS || '',
  SELF_HOSTED: '1',
  SIGNUP_CLOSED: process.env.MM_SIGNUP === 'closed' ? '1' : '',
};

const ctx = { waitUntil: (p) => Promise.resolve(p).catch((e) => console.error('achtergrondtaak', e?.message ?? e)) };

// ── Webapp ──
const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.webp': 'image/webp',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain; charset=utf-8',
  '.db': 'application/octet-stream',
  '.gz': 'application/gzip',
};

function serveStatic(req, res, pathname) {
  if (!WEB) return false;
  let rel = normalize(decodeURIComponent(pathname)).replace(/^([/\\])+/, '');
  if (rel.startsWith('..')) return false;
  let file = join(WEB, rel);
  if (!existsSync(file) || statSync(file).isDirectory()) {
    const index = join(file, 'index.html');
    // Onbekend pad zonder bestandsextensie: de app zelf (Flutter regelt de rest)
    file = existsSync(index) ? index : extname(rel) ? null : join(WEB, 'index.html');
  }
  if (!file || !existsSync(file)) return false;
  const type = TYPES[extname(file)] ?? 'application/octet-stream';
  const headers = {
    'content-type': type,
    // index.html en de service worker altijd opnieuw nakijken, de rest mag even in de cache
    'cache-control': /index\.html$|flutter_service_worker\.js$|version\.json$/.test(file) ? 'no-cache' : 'public, max-age=3600',
    'x-content-type-options': 'nosniff',
    'referrer-policy': 'no-referrer',
  };
  res.writeHead(200, headers);
  if (req.method === 'HEAD') return res.end(), true;
  createReadStream(file).pipe(res);
  return true;
}

// ── Node-verzoek -> Fetch-Request en terug ──
function clientIp(req) {
  if (TRUST_PROXY) {
    const fwd = req.headers['x-forwarded-for'];
    if (typeof fwd === 'string' && fwd) return fwd.split(',')[0].trim();
  }
  return req.socket.remoteAddress ?? 'onbekend';
}

function toRequest(req) {
  const headers = new Headers();
  for (const [k, v] of Object.entries(req.headers)) {
    if (Array.isArray(v)) for (const x of v) headers.append(k, x);
    else if (v !== undefined) headers.set(k, v);
  }
  headers.set('cf-connecting-ip', clientIp(req));
  const url = new URL(req.url, `http://${req.headers.host ?? 'localhost'}`);
  const hasBody = req.method !== 'GET' && req.method !== 'HEAD';
  return new Request(url, { method: req.method, headers, body: hasBody ? Readable.toWeb(req) : undefined, duplex: hasBody ? 'half' : undefined });
}

async function send(res, response) {
  const headers = {};
  response.headers.forEach((v, k) => {
    if (k === 'set-cookie') return;
    headers[k] = v;
  });
  const cookies = response.headers.getSetCookie?.() ?? [];
  if (cookies.length) headers['set-cookie'] = cookies;
  res.writeHead(response.status, headers);
  if (!response.body) return res.end();
  for await (const chunk of response.body) res.write(chunk);
  res.end();
}

const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://localhost');
    const p = url.pathname;
    if (p === '/health' || p.startsWith('/auth/') || p.startsWith('/v1/')) return await send(res, await worker.fetch(toRequest(req), env, ctx));
    if ((req.method === 'GET' || req.method === 'HEAD') && serveStatic(req, res, p)) return;
    res.writeHead(404, { 'content-type': 'application/json' });
    res.end('{"code":"NOT_FOUND"}');
  } catch (e) {
    console.error('verzoek mislukt', e);
    if (!res.headersSent) res.writeHead(500, { 'content-type': 'application/json' });
    res.end('{"code":"INTERNAL"}');
  }
});

// /v1/live: WebSocket met een ticket van /v1/live/ticket (src/live.js)
const wss = new WebSocketServer({ noServer: true });
server.on('upgrade', async (req, socket, head) => {
  try {
    const url = new URL(req.url, 'http://localhost');
    if (url.pathname !== '/v1/live') return socket.destroy();
    const t = await checkTicket(env, url.searchParams.get('ticket'));
    if (!t) {
      socket.write('HTTP/1.1 401 Unauthorized\r\nconnection: close\r\n\r\n');
      return socket.destroy();
    }
    wss.handleUpgrade(req, socket, head, (ws) => {
      const set = sockets.get(t.uid) ?? new Set();
      sockets.set(t.uid, set);
      // Hoogstens 20 tegelijk per gebruiker: de oudste gaat dicht
      const open = [...set];
      for (const c of open.slice(0, Math.max(0, open.length - 19))) c.ws.close(4000, 'too many connections');
      const conn = { ws, sid: t.sid, client: clientId(url.searchParams.get('client')) };
      set.add(conn);
      ws.on('message', (m) => {
        if (String(m) === 'ping') ws.send('pong');
      });
      ws.on('close', () => {
        set.delete(conn);
        if (!set.size) sockets.delete(t.uid);
      });
      ws.on('error', () => {});
    });
  } catch {
    socket.destroy();
  }
});

// ── Elke nacht: opruimen en een back-up van het databankbestand ──
async function nightly() {
  try {
    console.log('opruimen', JSON.stringify(await cleanup(DB)));
  } catch (e) {
    console.error('opruimen mislukt', e?.message ?? e);
  }
  if (KEEP_BACKUPS <= 0) return;
  try {
    const dir = join(DATA, 'backups');
    mkdirSync(dir, { recursive: true });
    const file = join(dir, `macromatrix-${new Date().toISOString().slice(0, 10)}.db`);
    rmSync(file, { force: true });
    raw.prepare('VACUUM INTO ?').run(file);
    const old = readdirSync(dir).filter((f) => /^macromatrix-\d{4}-\d{2}-\d{2}\.db$/.test(f)).sort().slice(0, -KEEP_BACKUPS);
    for (const f of old) rmSync(join(dir, f), { force: true });
    console.log(`back-up ${file}`);
  } catch (e) {
    console.error('back-up mislukt', e?.message ?? e);
  }
}
function scheduleNightly() {
  const now = new Date();
  const next = new Date(now);
  next.setHours(3, 30, 0, 0);
  if (next <= now) next.setDate(next.getDate() + 1);
  setTimeout(async () => {
    await nightly();
    scheduleNightly();
  }, next - now).unref();
}
scheduleNightly();

server.listen(PORT, () => {
  console.log(`MacroMatrix luistert op poort ${PORT} (${URL_}), gegevens in ${DATA}${WEB ? `, webapp uit ${WEB}` : ', zonder webapp'}`);
  if (env.SIGNUP_CLOSED) console.log('Nieuwe accounts staan uit (MM_SIGNUP=closed).');
});

for (const sig of ['SIGINT', 'SIGTERM']) {
  process.on(sig, () => {
    server.close();
    for (const set of sockets.values()) for (const c of set) c.ws.close(1001, 'server stopt');
    try {
      raw.close();
    } catch {}
    process.exit(0);
  });
}
