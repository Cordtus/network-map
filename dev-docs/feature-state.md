# Feature state

| Feature | Contract | Status | Last touched |
|---|---|---|---|
| `crawler.py` | BFS-crawl /net_info + port probing into `data/<slug>/` | verified (live via refresh.sh) | 2026-10-14 |
| `pex/` | Go PEX peer-gossip expansion, static musl binary | verified (live; v0.38 only, see README) | 2026-10-14 |
| `geolocate.py` | ipinfo/ip-api + RDAP WHOIS with disk caches | verified (live) | 2026-10-16 |
| `analyze.py` | insights.json generator | verified | 2026-11-30 |
| `ranking.py` | chain_ranking.json cross-network ranking | verified | 2026-11-30 |
| Map UI (`index.html`) | Leaflet map, clusters, filter search, theme + network switch, CSV export | verified | 2026-12-01 |
| Insights UI (`insights.html`) | Chart.js distributions, co-location tables, ranking table | verified | 2026-12-01 |
| Shared chrome (`theme.css`/`theme.js`) | Tokens + top bar + theme toggle for both pages | verified | 2026-12-01 |
| `refresh.sh` + cron on `netmap` container | Twice-daily pipeline + publish | verified (live) | 2026-11-30 |
