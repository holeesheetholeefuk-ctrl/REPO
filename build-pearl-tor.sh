#!/bin/bash
# Builds Pearl Wallet (Electron + oyster backend) FROM SOURCE with Tor integration and the
# Tor status/settings panel, producing an AppImage for Tails.
# Run on a normal Debian/Ubuntu x86_64 machine (NOT in Tails).
#
# Needs: git, gcc, g++, make, Go >= 1.26.6, Rust (rustup; version pinned by zk-pow/rust-toolchain.toml),
#        Node >= 22, pnpm. Keep this script, pearl-tor-integration.patch and pearl-tor-ui.patch together.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TAG=pearl-wallet-v3.0.0
export CGO_ENABLED=1 CGO_LDFLAGS_ALLOW='.*zk_pow_ffi.*'
 
for c in git gcc g++ make go cargo node pnpm; do command -v $c >/dev/null || { echo "missing: $c"; exit 1; }; done
for p in pearl-tor-integration.patch pearl-tor-ui.patch; do [ -f "$HERE/$p" ] || { echo "missing: $p"; exit 1; }; done
go version
 
WORK="${WORK:-$HOME/pearl-tor-build}"; mkdir -p "$WORK"; cd "$WORK"
[ -d pearl ] || git clone --branch "$TAG" --depth 1 https://github.com/pearl-research-labs/pearl.git pearl
cd pearl
git checkout -q "$TAG"; git reset -q --hard; git clean -fdq
 
echo "== 0/3 applying patches"
git apply --check "$HERE/pearl-tor-integration.patch"
git apply "$HERE/pearl-tor-integration.patch"
git apply --check "$HERE/pearl-tor-ui.patch"
git apply "$HERE/pearl-tor-ui.patch"
 
# One-line hook: import the Tor UI module from the Electron main entry. It must be an import
# (not a call) so it runs before index.ts's own top-level code and can pick the proxy address.
APPDIR=apps/apps/pearl-desktop-wallet
IDX="$APPDIR/src/main/index.ts"
if ! grep -q "services/tor-ui'" "$IDX"; then
  sed -i "0,/^} from '\.\/config\/consts';/s//&\nimport '.\/services\/tor-ui';/" "$IDX"
fi
grep -q "services/tor-ui'" "$IDX" || { echo "FAILED to hook tor-ui into $IDX (index.ts layout changed?)"; exit 1; }
echo "hooked: $(grep -n "services/tor-ui'" "$IDX")"
 
# Wallet-only build: remove the fee-estimate web request at the source. estimateFee() then
# resolves to null without touching the network (callers get "no estimate"). The app-level
# firewall in tor-ui.ts blocks any other non-local web request as a second layer.
BB="$APPDIR/src/main/clients/blockbook-client.ts"
node - "$BB" <<'NODE'
const fs = require('fs');
const f = process.argv[2];
let s = fs.readFileSync(f, 'utf8');
const re = /const response = await net\.fetch\([^\n]*estimatefee[^\n]*\);/;
if (!re.test(s)) { console.error('FAILED: estimateFee fetch not found in ' + f + ' (file layout changed?)'); process.exit(1); }
s = s.replace(re, "const response = { json: async () => ({ result: null as unknown }) }; // offline wallet: no fee web request\n        void net; void getBaseUrl; void numBlocks;");
fs.writeFileSync(f, s);
console.log('fee estimate web request removed');
NODE
 
echo "== 1/3 native libs (Rust ZK verifier, XMSS)"
( cd zk-pow && cargo run --release --no-default-features --bin build_cache src/circuit/v2_cache.bin src/v1/v1_cache.bin )
( cd zk-pow/bindings/go && RUSTFLAGS="${RUSTFLAGS:-} -C embed-bitcode=no" cargo build --release )
# Go's cgo rejects static libs that carry LLVM bitcode (.llvmbc). Native code is unaffected, so strip it.
LIB=zk-pow/bindings/go/target/release/libzk_pow_ffi.a
objcopy --remove-section .llvmbc --remove-section .llvmcmd "$LIB" || echo "objcopy warning (continuing)"
if objdump -h "$LIB" 2>/dev/null | grep -q llvmbc; then echo "WARNING: .llvmbc still present in $LIB"; else echo "llvmbc check OK"; fi
( cd xmss && make )
 
echo "== 2/3 oyster backend (with SOCKS5/Tor for SPV)"
mkdir -p "$APPDIR/bin"
go build -tags xmss,zkpow -o "$APPDIR/bin/oyster-linux-x64" -v ./wallet
 
echo "== 3/3 Electron app -> AppImage"
( cd apps && pnpm install --frozen-lockfile )
( cd "$APPDIR" && pnpm run build && npx electron-builder --linux AppImage --x64 )
 
OUT=$(ls "$APPDIR"/dist/*.AppImage | head -1)
cp "$OUT" "$HERE/"
sha256sum "$HERE/$(basename "$OUT")"
echo "Done. On Tails: copy to Persistent Storage, then run ./run-on-tails.sh <file>"
