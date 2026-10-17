#!/usr/bin/env bash
# One-shot pipeline: crawl the network -> geolocate -> serve a local map.
#
# Usage:
#   ./run.sh --network osmosis
#   ./run.sh --network secretnetwork --seed https://rpc.secretnetwork.pathrocknetwork.org --time 120
#   ./run.sh --network osmosis --deep --workers 80
#
# --network <slug> selects the network (data lives in data/<slug>/); it defaults
# to the first --chain name given, else "secretnetwork". Extra flags are passed
# through to crawler.py (see `python3 crawler.py --help`).
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

PORT="${PORT:-8000}"

# Consume run.sh-level flags; everything else goes to crawler.py.
NETWORK=""
CHAIN=""
ARGS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --network=*) NETWORK="${1#--network=}"; shift ;;
        --network) NETWORK="$2"; shift 2 ;;
        --chain=*) CHAIN="${1#--chain=}"; ARGS+=("$1"); shift ;;
        --chain) CHAIN="$2"; ARGS+=("$1" "$2"); shift 2 ;;
        *) ARGS+=("$1"); shift ;;
    esac
done

NETWORK="${NETWORK:-${CHAIN:-secretnetwork}}"
DATA_DIR="${DATA_DIR:-$DIR/data/$NETWORK}"

# No explicit chain: seed from the chain-registry using the network slug.
if [[ -z "$CHAIN" ]]; then
    ARGS+=(--chain "$NETWORK")
fi

# Local basemap config (CARTO key goes here, not in git)
[ -f config.js ] || cp config.example.js config.js

echo "==> Crawling network: $NETWORK"
python3 crawler.py --data-dir "$DATA_DIR" "${ARGS[@]}"

echo "==> Expanding network via P2P/PEX peer gossip"
PEX_BIN="$DIR/pex/pex_crawler"
if [ -f "$DATA_DIR/pex_seeds.json" ] && [ -s "$DATA_DIR/pex_seeds.json" ]; then
    if [ ! -x "$PEX_BIN" ]; then
        echo "    building pex_crawler..."
        (cd "$DIR/pex" && CGO_ENABLED=0 go build -buildvcs=false -o pex_crawler .)
    fi
    SEEDS=$(python3 -c "import json,sys;print(','.join(json.load(open('$DATA_DIR/pex_seeds.json'))))" 2>/dev/null || true)
    NETWORK_ID=$(python3 -c "
import json,sys
d=json.load(open('$DATA_DIR/endpoints.json'))
print(next(iter(d.values()))['chain_id'])" 2>/dev/null || true)
    if [ -n "$SEEDS" ] && [ -n "$NETWORK_ID" ]; then
        # PEX rewrites peer_ips.json with only the peers it verified. Snapshot
        # the crawler's /net_info peers so a PEX run that cannot handshake
        # (newer CometBFT P2P versions, e.g. Celestia) does not wipe them, then
        # merge this run's crawler peers with the PEX-verified set.
        PEER_SNAPSHOT="$DATA_DIR/.peer_ips.crawler.json"
        cp "$DATA_DIR/peer_ips.json" "$PEER_SNAPSHOT" 2>/dev/null || true
        "$PEX_BIN" --seeds "$SEEDS" --network "$NETWORK_ID" --time "${PEX_TIME:-1800}" \
            --out "$DATA_DIR/peer_ips.json" --json "$DATA_DIR/pex_peers.json"
        python3 - "$PEER_SNAPSHOT" "$DATA_DIR/peer_ips.json" <<'PY'
import json, sys

def load(path):
    try:
        return json.load(open(path))
    except (OSError, ValueError):
        return {}

crawler, pex = load(sys.argv[1]), load(sys.argv[2])
if crawler:
    with open(sys.argv[2], "w") as fh:
        json.dump({**crawler, **pex}, fh, indent=2)  # PEX timestamp wins on overlap
PY
        rm -f "$PEER_SNAPSHOT"
    else
        echo "    no pex seeds/chain-id available; skipping PEX expansion"
    fi
else
    echo "    no pex_seeds.json (run with --chain=<name> or RPC-reachable seeds); skipping PEX expansion"
fi

echo "==> Geolocating hosts"
python3 geolocate.py --data-dir "$DATA_DIR" --network "$NETWORK"

echo "==> Building insights dashboard"
python3 analyze.py --data-dir "$DATA_DIR" --network "$NETWORK"

echo "==> Building cross-network distribution/decentralization ranking"
python3 ranking.py --data-dir "$DIR/data"

# Scheduled/headless runs set NO_SERVE=1 to skip the local server + browser.
if [[ -n "${NO_SERVE:-}" ]]; then
    echo "==> NO_SERVE set; skipping local server"
    exit 0
fi

echo "==> Serving at http://127.0.0.1:$PORT/index.html?network=$NETWORK (map) and /insights.html?network=$NETWORK (insights)"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$DIR" >/dev/null 2>&1 &
SERVER_PID=$!
trap 'kill "$SERVER_PID" 2>/dev/null || true' EXIT

sleep 1
if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "http://127.0.0.1:$PORT/index.html?network=$NETWORK" >/dev/null 2>&1 || true
fi
echo "Press Ctrl-C to stop the server."
wait "$SERVER_PID"