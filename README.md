# Pearl Wallet + Tor (Tails) – source build kit

| File | Purpose |
|---|---|
| `build-pearl-tor.sh` | Clones `pearl-wallet-v3.0.0`, applies both patches, builds everything, outputs the AppImage |
| `pearl-tor-integration.patch` | Your original patch: SOCKS5/Tor for the Go backend, Electron proxy switches, fail-closed |
| `pearl-tor-ui.patch` | NEW: Tor status badge + settings panel (2 new files, no existing file edited) |
| `run-on-tails.sh` | Runs the AppImage on Tails (`--no-sandbox`) |
| `.github/workflows/build.yml` | GitHub Actions: builds the AppImage on a runner (manual run, or push a `v*` tag to publish a Release) |
| `new-files/` | Plain copies of the new sources for reading (`tor-ui-preload.js` is the source of the embedded one) |

Build (normal Debian/Ubuntu x86_64, not Tails): `./build-pearl-tor.sh`
Run on Tails: copy the AppImage to Persistent Storage, `./run-on-tails.sh Pearl-Wallet-Tor-*.AppImage`

## What the panel does
- Badge (bottom-left): grey = checking, green = proxy reachable, red = Tor unreachable / wallet not connecting
  (fail-closed), amber = Tor disabled via `PEARL_NO_TOR`.
- Click it: status, proxy address (default `127.0.0.1:9050`, saved in `~/.config/pearl-wallet-tor/settings.json`,
  applied by "Save & restart"), and a "what goes through Tor" list with tooltips.
- `PEARL_TOR_PROXY` env var overrides the saved address; the panel then shows it read-only.
- The panel cannot turn Tor off.

## Wallet-only
- Fee estimates: the build script rewrites `estimateFee()` so it makes no web request (returns `null`).
- Update checks and any other web request: cancelled by an app-level block on every non-local http(s)/ws(s) request
  (the panel shows how many were blocked). Wallet sync is unaffected: the Go backend dials peers itself via SOCKS5.
- One exception: the optional PRL price lookup (below).

## PRL price
- A `PRL $x.xx` pill next to the Tor badge; click for USD, EUR, PRL in BTC and PRL in XMR, plus the update time.
- One request to `api.coingecko.com/api/v3/simple/price` for `pearl-research`, `bitcoin`, `monero`, every 5 minutes.
  It carries only coin names, nothing about your wallet. It goes through the Tor proxy and is only made while the
  proxy is reachable (never when Tor is disabled), so it cannot leak your IP.
- On by default; untick "Show PRL price" in the panel to stop all price requests (saved).
- If CoinGecko renames the listing, run with `PEARL_PRICE_COIN_ID=<new-id> ./run-on-tails.sh ...`.
- Indicative only: PRL trades on a few small exchanges, so the price you get when selling can differ.

## Known limits
- "Reachable" means the SOCKS5 proxy answers, not that Tor circuits are healthy.
- `estimateFee()` now returns `null`; I could not see its callers, so check the send screen shows no fee suggestion
  gracefully. Fees are still set by the wallet backend.
- The web block and the badge use Electron's default session. If the wallet uses a custom session/partition, they won't apply.
- The price comes from a free CoinGecko endpoint with rate limits; if it errors, the panel keeps the last price and marks it old.
- Not compiled against the real Pearl repo: tested with a mocked Electron, strict `tsc`, and headless Chromium.
