#!/bin/bash
# Run the Tor-patched Pearl Wallet on Tails. Usage: ./run-on-tails.sh Pearl-Wallet-Tor-*.AppImage
set -euo pipefail
f="${1:?usage: $0 <AppImage>}"
chmod +x "$f"
# Tails' Tor SOCKS port; change it in the wallet's Tor panel, or export PEARL_TOR_PROXY=host:port.
exec "$f" --no-sandbox
