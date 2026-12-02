#!/usr/bin/env bash
# Scheduled refresh: re-crawl + geolocate every network, then publish the web
# assets into the served directory.
#
# Geolocation stays cheap because geo_cache.json / whois_cache.json persist in
# data/: each run only looks up newly-seen IPs. This script must NOT use
# --force or --ipapi-enrich, and the caches must never be deleted.
#
# Usage: refresh.sh [--time SECONDS] [--publish-only]
#   --time SECONDS  crawler time cap per network (default 14400 = 4h)
#   --publish-only  skip crawling; just republish the current data
#
# The time caps are safety nets, not targets: crawler.py / pex_crawler exit as
# soon as their work queue is exhausted. Caps must be large enough that
# over_time does not fire mid-crawl and cut discovery short (a full sweep of a
# big chain can take ~40 min for one iteration).
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

NETWORKS=(secretnetwork osmosis celestia genesisl1 terra2)
PUBLISH_DIR="${PUBLISH_DIR:-/srv/network-map}"
CRAWL_TIME="${CRAWL_TIME:-14400}"

# Called by cron with a minimal environment. Skip a cycle if the previous
# refresh is still running (a full sweep can take hours). flock is released by
# the kernel when this process dies — even on SIGKILL — so there is no stale
# lock to clean up. The [ -d ] check only bridges the old mkdir-based lock.
LOCK="/run/netmap-refresh.lock"
if [ -d "$LOCK" ]; then
    echo "refresh already running (lock dir present); skipping"
    exit 0
fi
exec 9>"$LOCK"
if ! flock -n 9; then
    echo "refresh already running; skipping"
    exit 0
fi

crawl_time=$CRAWL_TIME
publish_only=""
case "${1:-}" in
    --time) crawl_time="${2:?--time requires a value}" ;;
    --publish-only) publish_only=1 ;;
esac

publish() {
    local src="$1" dst="$2"
    cp "$src" "$dst.tmp"
    mv "$dst.tmp" "$dst"   # atomic per file: httpd never serves a partial write
}

if [[ -z "$publish_only" ]]; then
    rc=0
    for net in "${NETWORKS[@]}"; do
        echo "==> refresh $net"
        # One network failing (bad registry name, first-run crawl) must not
        # stop the others from publishing.
        if ! NO_SERVE=1 "$DIR/run.sh" --network "$net" --time "$crawl_time"; then
            echo "==> refresh $net FAILED; continuing with remaining networks"
            rc=1
        fi
    done
fi

echo "==> publishing web assets to $PUBLISH_DIR"
install -d "$PUBLISH_DIR/data"
for f in index.html insights.html networks.js theme.css theme.js favicon.svg config.js; do
    publish "$DIR/$f" "$PUBLISH_DIR/$f"
done
publish "$DIR/data/chain_ranking.json" "$PUBLISH_DIR/data/chain_ranking.json"
for net in "${NETWORKS[@]}"; do
    install -d "$PUBLISH_DIR/data/$net"
    for f in geolocations.js insights.json nodes.csv; do
        publish "$DIR/data/$net/$f" "$PUBLISH_DIR/data/$net/$f"
    done
done

echo "==> refresh complete $(date -u +%FT%TZ)"
exit "${rc:-0}"
