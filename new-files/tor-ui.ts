// Tor status + settings panel support (main process).
//
// - Resolves which SOCKS5 proxy the wallet uses BEFORE the rest of the main process runs
//   (this module is imported from index.ts, so its top level runs first) and exports it as
//   PEARL_TOR_PROXY, which the existing Tor patch already honours.
// - Probes the proxy every few seconds (SOCKS5 greeting) and tells the windows.
// - Blocks every non-local web request (wallet-only app: no fee lookups, no update checks),
//   except one optional price lookup (CoinGecko, through the Tor proxy, no wallet data in it).
// - Serves the settings panel that tor-ui-preload injects into the window.
//
// Priority for the proxy address: PEARL_TOR_PROXY env > saved setting > 127.0.0.1:9050.
// PEARL_NO_TOR=1 still disables Tor entirely (and the badge then shows it loudly).
// The panel can only change the address; it cannot switch Tor off.

import { app, ipcMain, net, session, webContents } from 'electron';
import * as fs from 'node:fs';
import * as nodeNet from 'node:net';
import * as path from 'node:path';
import { TOR_UI_PRELOAD_SOURCE } from './tor-ui-preload-source';

export type TorState = 'checking' | 'connected' | 'unreachable' | 'disabled';
type Source = 'env' | 'settings' | 'default' | 'disabled';

export interface TorSnapshot {
  state: TorState;
  source: Source;
  activeProxy: string | null; // what this process is actually using
  savedProxy: string | null; // what is stored for the next start
  defaultProxy: string;
  restartRequired: boolean;
  isLocal: boolean;
  checkedAt: number | null;
  blockedCount: number;
  price: PriceSnapshot;
}

export type PriceStatus = 'off' | 'waiting' | 'ok' | 'stale' | 'error';
export interface PriceSnapshot {
  enabled: boolean;
  status: PriceStatus;
  coinId: string;
  usd: number | null;
  eur: number | null;
  btc: number | null; // price of 1 PRL in BTC
  xmr: number | null; // price of 1 PRL in XMR
  updatedAt: number | null; // ms epoch of the data itself
  error: string | null;
}
interface PriceData {
  usd: number;
  eur: number | null;
  btc: number | null;
  xmr: number | null;
  updatedAt: number;
}

const DEFAULT_PROXY = '127.0.0.1:9050';
const CHECK_INTERVAL_MS = 5000;
const PROBE_TIMEOUT_MS = 4000;

const dataDir = path.join(app.getPath('appData'), 'pearl-wallet-tor');
const settingsFile = path.join(dataDir, 'settings.json');
const preloadFile = path.join(dataDir, 'tor-ui-preload.js');

export function parseProxy(value: unknown): { host: string; port: number; normalized: string } | null {
  if (typeof value !== 'string') return null;
  const m = /^(\[[0-9a-fA-F:]+\]|[A-Za-z0-9.-]+):(\d{1,5})$/.exec(value.trim());
  if (!m) return null;
  const port = Number(m[2]);
  if (port < 1 || port > 65535) return null;
  const host = m[1];
  return { host, port, normalized: `${host}:${port}` };
}

export function isLocalHost(host: string): boolean {
  const h = host.replace(/^\[|\]$/g, '').toLowerCase();
  return h === 'localhost' || h === '::1' || /^127\.\d+\.\d+\.\d+$/.test(h);
}

interface Settings {
  proxy?: string;
  showPrice?: boolean;
}

function readSettings(): Settings {
  try {
    const raw = JSON.parse(fs.readFileSync(settingsFile, 'utf8')) as { proxy?: unknown; showPrice?: unknown };
    const out: Settings = {};
    const p = parseProxy(raw.proxy);
    if (p) out.proxy = p.normalized;
    if (typeof raw.showPrice === 'boolean') out.showPrice = raw.showPrice;
    return out;
  } catch {
    return {};
  }
}

function writeSettings(patch: Settings): void {
  fs.mkdirSync(dataDir, { recursive: true });
  fs.writeFileSync(settingsFile, JSON.stringify({ ...readSettings(), ...patch }, null, 2), { mode: 0o600 });
}

function readSavedProxy(): string | null {
  return readSettings().proxy ?? null;
}

function writeSavedProxy(proxy: string): void {
  writeSettings({ proxy });
}

// ---- Runs at import time, before index.ts's own top-level code -------------------------
let source: Source;
if (process.env.PEARL_TOR_PROXY) {
  source = 'env';
} else if (process.env.PEARL_NO_TOR) {
  source = 'disabled';
} else {
  const saved = readSavedProxy();
  process.env.PEARL_TOR_PROXY = saved ?? DEFAULT_PROXY;
  source = saved ? 'settings' : 'default';
}
const activeProxy: string | null = process.env.PEARL_TOR_PROXY ?? null;
// ----------------------------------------------------------------------------------------

let state: TorState = source === 'disabled' ? 'disabled' : 'checking';
let checkedAt: number | null = null;
let blockedCount = 0;

const PRICE_URL = 'https://api.coingecko.com/api/v3/simple/price';
const PRICE_INTERVAL_MS = 5 * 60 * 1000;
const PRICE_TIMEOUT_MS = 45000; // Tor is slow
const PRICE_STALE_AFTER_MS = 15 * 60 * 1000;
const PRICE_MIN_GAP_MS = 15000; // manual refresh rate limit
// CoinGecko id of the coin to price. Override with PEARL_PRICE_COIN_ID if the listing is renamed.
const priceCoinId = /^[a-z0-9-]{1,64}$/.test(process.env.PEARL_PRICE_COIN_ID ?? '')
  ? (process.env.PEARL_PRICE_COIN_ID as string)
  : 'pearl-research';
let priceEnabled = readSettings().showPrice !== false; // default on, can be switched off in the panel
let priceData: PriceData | null = null;
let priceError: string | null = null;
let priceBusy = false;
let priceLastAttempt = 0;

function snapshot(): TorSnapshot {
  const saved = readSavedProxy();
  const parsed = parseProxy(activeProxy);
  return {
    state,
    source,
    activeProxy,
    savedProxy: saved,
    defaultProxy: DEFAULT_PROXY,
    restartRequired: source !== 'env' && source !== 'disabled' && saved !== null && saved !== activeProxy,
    isLocal: parsed ? isLocalHost(parsed.host) : true,
    checkedAt,
    blockedCount,
    price: priceSnapshot(),
  };
}

// SOCKS5 greeting: send "version 5, 1 method, no-auth"; any SOCKS5 server answers with 0x05.
function probeSocks(host: string, port: number): Promise<boolean> {
  return new Promise((resolve) => {
    let done = false;
    const sock = nodeNet.createConnection({ host: host.replace(/^\[|\]$/g, ''), port });
    const finish = (ok: boolean) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      sock.destroy();
      resolve(ok);
    };
    const timer = setTimeout(() => finish(false), PROBE_TIMEOUT_MS);
    sock.once('connect', () => sock.write(Buffer.from([0x05, 0x01, 0x00])));
    sock.once('data', (d: Buffer) => finish(d.length >= 2 && d[0] === 0x05));
    sock.once('error', () => finish(false));
    sock.once('close', () => finish(false));
  });
}

function num(v: unknown): number | null {
  return typeof v === 'number' && Number.isFinite(v) && v > 0 ? v : null;
}

// CoinGecko /simple/price answer: { "<id>": {usd, eur, last_updated_at}, bitcoin: {...}, monero: {...} }.
export function parsePriceResponse(json: unknown, id: string): PriceData | null {
  if (typeof json !== 'object' || json === null) return null;
  const root = json as Record<string, Record<string, unknown> | undefined>;
  const coin = root[id];
  const usd = num(coin?.usd);
  if (!coin || usd === null) return null;
  const btcUsd = num(root.bitcoin?.usd);
  const xmrUsd = num(root.monero?.usd);
  const ts = num(coin.last_updated_at);
  return {
    usd,
    eur: num(coin.eur),
    btc: btcUsd ? usd / btcUsd : null,
    xmr: xmrUsd ? usd / xmrUsd : null,
    updatedAt: ts ? ts * 1000 : Date.now(),
  };
}

function priceSnapshot(): PriceSnapshot {
  let status: PriceStatus;
  if (!priceEnabled) status = 'off';
  else if (priceData) status = Date.now() - priceData.updatedAt > PRICE_STALE_AFTER_MS ? 'stale' : 'ok';
  else if (source === 'disabled' || state !== 'connected') status = 'waiting';
  else status = priceError ? 'error' : 'waiting';
  return {
    enabled: priceEnabled,
    status,
    coinId: priceCoinId,
    usd: priceData?.usd ?? null,
    eur: priceData?.eur ?? null,
    btc: priceData?.btc ?? null,
    xmr: priceData?.xmr ?? null,
    updatedAt: priceData?.updatedAt ?? null,
    error: priceError,
  };
}

// Only ever runs while the Tor proxy answers and Tor is not disabled, so it cannot leak your IP:
// the request goes through the app's SOCKS5 proxy setting and has no direct fallback.
async function fetchPrice(force = false): Promise<void> {
  if (!priceEnabled || priceBusy) return;
  if (source === 'disabled' || state !== 'connected') return;
  if (force && Date.now() - priceLastAttempt < PRICE_MIN_GAP_MS) return;
  priceBusy = true;
  priceLastAttempt = Date.now();
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), PRICE_TIMEOUT_MS);
  try {
    const url = `${PRICE_URL}?ids=${priceCoinId},bitcoin,monero&vs_currencies=usd,eur&include_last_updated_at=true`;
    const res = await net.fetch(url, { signal: ctrl.signal, headers: { Accept: 'application/json' } });
    if (!res.ok) throw new Error(`price service answered HTTP ${res.status}`);
    const parsed = parsePriceResponse(await res.json(), priceCoinId);
    if (!parsed) throw new Error(`no price for "${priceCoinId}" in the answer`);
    priceData = parsed;
    priceError = null;
  } catch (err) {
    priceError = (err as Error).name === 'AbortError' ? 'timed out' : (err as Error).message;
  } finally {
    clearTimeout(timer);
    priceBusy = false;
    broadcast();
  }
}

function broadcast(): void {
  const snap = snapshot();
  for (const wc of webContents.getAllWebContents()) {
    if (!wc.isDestroyed()) wc.send('tor-ui:status', snap);
  }
}

async function check(): Promise<void> {
  if (source === 'disabled') return;
  const parsed = parseProxy(activeProxy);
  const next: TorState = parsed && (await probeSocks(parsed.host, parsed.port)) ? 'connected' : 'unreachable';
  checkedAt = Date.now();
  if (next !== state) {
    state = next;
    broadcast();
    if (next === 'connected') void fetchPrice();
  }
}

// Wallet-only network policy: the app has no business talking to the web. Any http(s)/ws(s)
// request to a non-loopback host from the default session is cancelled (loopback stays open for
// the local wallet backend and the dev server). Wallet sync does not use this path: the Go
// backend dials peers itself, through the SOCKS5 proxy. The one exception is the price lookup.
export function shouldBlockUrl(rawUrl: string): boolean {
  let u: URL;
  try {
    u = new URL(rawUrl);
  } catch {
    return false;
  }
  if (!/^(https?|wss?):$/.test(u.protocol)) return false; // file:, data:, blob:, devtools:, ...
  if (priceEnabled && u.protocol === 'https:' && u.origin + u.pathname === PRICE_URL) return false; // the price lookup
  return !isLocalHost(u.hostname);
}

function installWebFirewall(): void {
  session.defaultSession.webRequest.onBeforeRequest((details, callback) => {
    if (shouldBlockUrl(details.url)) {
      blockedCount += 1;
      try {
        console.warn('[tor-ui] blocked web request to', new URL(details.url).hostname);
      } catch {
        /* ignore */
      }
      callback({ cancel: true });
    } else {
      callback({});
    }
  });
}

ipcMain.handle('tor-ui:get', () => snapshot());

ipcMain.handle('tor-ui:recheck', async () => {
  await check();
  return snapshot();
});

ipcMain.handle('tor-ui:save', (_e, value: unknown, confirmedNonLocal: unknown) => {
  if (source === 'env' || source === 'disabled') {
    return { ok: false, message: 'The proxy is fixed by an environment variable.' };
  }
  const p = parseProxy(value);
  if (!p) {
    return { ok: false, message: 'Enter the proxy as host:port, for example 127.0.0.1:9050.' };
  }
  if (!isLocalHost(p.host) && confirmedNonLocal !== true) {
    return {
      ok: false,
      needsConfirm: true,
      message:
        `${p.normalized} is not on this computer. The proxy operator and your local network would see that ` +
        'you are running this wallet. Use it anyway?',
    };
  }
  try {
    writeSavedProxy(p.normalized);
  } catch (err) {
    return { ok: false, message: `Could not save: ${(err as Error).message}` };
  }
  return { ok: true };
});

ipcMain.handle('tor-ui:price-toggle', (_e, enabled: unknown) => {
  priceEnabled = enabled === true;
  try {
    writeSettings({ showPrice: priceEnabled });
  } catch {
    /* keep the in-memory choice for this session */
  }
  if (priceEnabled) void fetchPrice();
  broadcast();
  return snapshot();
});

ipcMain.handle('tor-ui:price-refresh', async () => {
  await fetchPrice(true);
  return snapshot();
});

ipcMain.handle('tor-ui:restart', () => {
  app.relaunch();
  app.exit(0);
});

app.whenReady().then(() => {
  try {
    installWebFirewall();
  } catch (err) {
    console.error('[tor-ui] could not install web request block:', err);
  }
  try {
    fs.mkdirSync(dataDir, { recursive: true });
    fs.writeFileSync(preloadFile, TOR_UI_PRELOAD_SOURCE, { mode: 0o600 });
    // Electron >= 35 has registerPreloadScript; older versions use setPreloads.
    const ses = session.defaultSession as unknown as {
      registerPreloadScript?: (s: { type: 'frame'; filePath: string }) => string;
      getPreloads?: () => string[];
      setPreloads?: (p: string[]) => void;
    };
    if (typeof ses.registerPreloadScript === 'function') {
      ses.registerPreloadScript({ type: 'frame', filePath: preloadFile });
    } else if (ses.setPreloads && ses.getPreloads) {
      ses.setPreloads([...ses.getPreloads(), preloadFile]);
    }
  } catch (err) {
    console.error('[tor-ui] could not install status panel:', err);
  }
  void check();
  setInterval(() => void check(), CHECK_INTERVAL_MS).unref();
  setInterval(() => void fetchPrice(), PRICE_INTERVAL_MS).unref();
});
