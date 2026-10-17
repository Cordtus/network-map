#!/bin/sh
# Netmap freshness check (run from cron): warn via syslog when the published
# site data has not been refreshed within MAX_AGE seconds. Covers a refresh
# that runs but never publishes (e.g. the pipeline aborting before the publish
# step). A dead crond is covered separately by supervise-daemon on the crond
# init script, so this only needs to catch "the pipeline is not publishing".
#
# Exit 0 = fresh, 1 = stale. Overridable for testing:
#   SERVED=/path/to/file MAX_AGE=10 ./check-refresh.sh
set -eu

SERVED="${SERVED:-/srv/network-map/data/chain_ranking.json}"
MAX_AGE="${MAX_AGE:-93600}"   # 26h = two 12h cycles + a full run's runtime

age=$(( $(date +%s) - $(stat -c %Y "$SERVED") ))
if [ "$age" -gt "$MAX_AGE" ]; then
    logger -t netmap -p cron.err \
        "STALE: $SERVED is $((age / 3600))h old (max ${MAX_AGE}s); refresh is not publishing"
    exit 1
fi
exit 0
