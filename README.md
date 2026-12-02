# Network Map

Crawl CometBFT / Cosmos-SDK networks from a single endpoint, geolocate every
node (with ISP + WHOIS), and plot them on a map with an insights dashboard.
A dropdown in the header switches between supported networks.

Live deployment: https://netmap.basementnodes.ca

## Supported networks

Defined in `networks.js`. Each network keeps its own data in `data/<slug>/`.

| Network | Slug | Chain-id |
|---|---|---|
| Secret Network | `secretnetwork` | `secret-4` |
| Osmosis | `osmosis` | `osmosis-1` |
| Celestia | `celestia` | `celestia` |
| GenesisL1 | `genesisl1` | `genesis_29-2` |
| Terra | `terra2` | `phoenix-1` |

## What it does

1. **Crawl** (`crawler.py`) — seeds from your endpoint (RPC/REST/gRPC) and/or the
   cosmos chain-registry, BFS-crawls `/net_info`, and probes peer IPs across
   common + digit-variation RPC ports (port-first, polite, rate-limited).
2. **P2P expansion** (`pex/`) — a Go helper that speaks the real CometBFT P2P
   protocol (SecretConnection + MConnection + PEX reactor) to ask every node for
   its peer address book. This reveals the full network even when nodes hide RPC.
3. **Geolocate** (`geolocate.py`) — ipinfo.io primary, ip-api.com fallback, RDAP
   WHOIS per IP. Cached on disk.
4. **Analyze** (`analyze.py`) — ISP / country / region / timezone
   distribution dashboard, plus shared-subnet grouping (endpoints in one
   IPv4 /24 — same routed LAN or provider block; often one operator, not
   proof of a datacenter).
5. **Serve** — a local static server with the Leaflet map and the dashboards.

## Quick start

```bash
./run.sh --network secretnetwork
./run.sh --network osmosis
```

`--network <slug>` selects the network (default: the first `--chain` given,
else `secretnetwork`) and runs the whole pipeline into `data/<slug>/`. The
chain-id is auto-detected from the live network; if you pass `--chain`, the
chain-registry name is used (it usually matches the slug):

```bash
./run.sh --network osmosis --chain osmosis --deep --workers 80 --time 600
```

Seed from a single endpoint instead (chain-id auto-detected):

```bash
./run.sh --network secretnetwork --seed https://rpc.secretnetwork.pathrocknetwork.org
```

More options (deep port scan, workers, time, ...):

```bash
python3 crawler.py --help
```

## Requirements

- Python 3.11+ with `requests` (`pip install requests`)
- Go 1.21+ (only needed for the P2P/PEX expansion; `pex_crawler` builds on
  first run against the published CometBFT module — no local checkout needed)

## Setup

```bash
git clone git@github.com:Cordtus/network-map.git
cd network-map
pip install requests
```

The geolocation step reads your ipinfo.io token from the `IPINFO_TOKEN`
environment variable (or `--ipinfo-token`); without one it uses ipinfo's
anonymous tier and falls back to ip-api. Set it before running:

```bash
export IPINFO_TOKEN=your_token
```

Optionally enrich each IP with ip-api datacenter flags (`hosting` / `mobile` /
`proxy`) — opt-in, rate-limited to ~45/min so a full network takes a while:

```bash
python3 geolocate.py --data-dir data/osmosis --ipapi-enrich
```

## Web data layout

Each network's web assets live in its own data dir, so the dropdown can switch
without server-side logic:

| File | Contents |
|---|---|
| `data/<slug>/geolocations.js` | map data (loaded by `index.html`) |
| `data/<slug>/insights.json` | insights data (fetched by `insights.html`) |
| `data/<slug>/nodes.csv` | full flat export |

Open `index.html?network=<slug>` (or `insights.html?network=<slug>`) to view a
specific network; the header dropdown navigates between them.

### Basemap (optional CARTO API key)

The map uses keyless OpenStreetMap tiles by default (dark mode applies a
night-view filter). To use CARTO basemaps instead, set your API key in
`config.js` (create it from `config.example.js`; it is git-ignored):

```js
window.BASEMAP_KEY = "your_carto_basemap_key";
```

With a key, the map serves CARTO `voyager` (light) / `dark_all` (dark) tiles.
CARTO's free tier permits 5M tile requests/month and requires prominent
attribution to both OpenStreetMap and CARTO. Do not proxy or cache the tiles
server-side.

## Per-node data fields

| Field | Meaning |
|---|---|
| `host`, `ip`, `latitude`, `longitude` | node identifier + coordinates. `host` is the identity the crawl discovered: a domain when any seed or endpoint carried one, otherwise the bare IP (PEX gossip only announces `IP:port`, so nodes first seen there are labeled by IP) |
| `city`, `region`, `country`, `countryCode` | geographic location |
| `timezone` | IANA timezone (e.g. `Asia/Kolkata`) |
| `postal` | postal / ZIP code |
| `hostname` | reverse-DNS / PTR name (e.g. `ns5021787.ip-148-113-1.net`) |
| `asn`, `org` | autonomous system number + provider/ISP (e.g. `AS16276`, `OVH SAS`) |
| `whois.{netname,org,cidr,abuse}` | RDAP registry record (allocated block, registrant, abuse contact) |
| `hosting`, `mobile`, `proxy` | ip-api datacenter flags (via `--ipapi-enrich`) |
| `moniker`, `chain`, `archive`, `fresh` | on-chain node metadata |
| `rpc`, `rest` | live endpoints when the node exposes them |

## Outputs

Per network under `data/<slug>/`:

| File | Contents |
|---|---|
| `peer_ips.json` | all discovered node IPs |
| `good_ips.json` | hosts that expose RPC |
| `nodes.json` | node metadata (moniker, archive, endpoints) |
| `all_nodes.json` | geo + ISP + WHOIS + flags per node |
| `nodes.csv` | full flat export (host, geo, timezone, ASN, ISP, WHOIS, ...) |
| `geolocations.js` | map data (loaded by `index.html`) |
| `insights.json` | insights data (fetched by `insights.html`) |

## Layout

- `crawler.py` — RPC crawler + port probing + chain-registry seeding
- `pex/main.go` — P2P/PEX peer-gossip crawler (Go, uses CometBFT)
- `geolocate.py` — geolocation + WHOIS + enrichment (cached)
- `analyze.py` — insights data generator
- `ranking.py` — cross-network distribution / decentralization ranking (`data/chain_ranking.json`)
- `networks.js` — supported network registry (drives the header dropdown)
- `theme.css` / `theme.js` — shared UI tokens, chrome, and theme toggle for both pages
- `index.html` — Leaflet map
- `insights.html` — ISP / country / region / timezone dashboards
- `run.sh` — end-to-end pipeline + local server (`NO_SERVE=1` skips the server)
- `refresh.sh` — headless pipeline for every network, then publish (see Deployment)

## Deployment

The live site (https://netmap.basementnodes.ca) is served from a dedicated LXD
container `netmap` on host `nodev2`:

- `/opt/network-map` — this repo plus the persistent caches in `data/<slug>/`
- `/srv/network-map` — published web assets, served by busybox `httpd` on `:8080`
- `refresh.sh` runs the whole pipeline for every network and republishes the
  assets; `cron` runs it twice a day (`/etc/crontabs/root`). It takes a lock so
  a long run is never overlapped by the next cycle.
- `crond` is supervised (`supervise-daemon` in `/etc/init.d/crond`), so a crash
  respawns it instead of silently stopping every refresh. `check-refresh.sh`
  runs from cron every 2h and logs a `cron.err` line to syslog when the
  published data is older than 26h — the signal that the pipeline is not
  publishing (e.g. a refresh aborting before its publish step).
- Time caps (`--time`) are safety nets, not targets: `crawler.py` and
  `pex_crawler` exit as soon as their work queue is exhausted. The caps are set
  high (`refresh.sh` defaults to 4h per network, PEX to 30 min) so `over_time`
  never fires mid-crawl and cuts discovery short — a full sweep of a large chain
  can spend ~40 min in a single iteration.
- `caddy` reverse-proxies `netmap.basementnodes.ca` to `netmap:8080`.

Geolocation cost is bounded by the on-disk caches. `refresh.sh` never passes
`--force` or `--ipapi-enrich`, so repeat runs only query newly-seen IPs. Never
delete `data/<slug>/geo_cache.json` or `whois_cache.json`: with caches present a
refresh is a handful of lookups; with them gone it is one lookup per known host.

`pex_crawler` is shipped as a static binary (`CGO_ENABLED=0 go build`); rebuild
and push it when `pex/main.go` changes. The build must stay static: the
container is musl/Alpine with no glibc loader, so a dynamically-linked binary
fails to exec, and because `run.sh` runs under `set -e` that abort silently
kills the whole refresh before it publishes. `run.sh`'s auto-build sets
`CGO_ENABLED=0` for this reason.

### P2P version coverage

`pex_crawler` is built against CometBFT v0.38. Chains on the newer v1.x P2P
protocol (e.g. Celestia, which runs `celestiaorg/celestia-core`) complete the
transport handshake but drop the connection before answering a PEX request, so
PEX finds nothing for them. `run.sh` therefore merges the crawler's `/net_info`
peers with the PEX-verified set instead of letting PEX overwrite `peer_ips.json`
— otherwise a PEX run that cannot handshake wipes every peer the crawler learned.
Such chains are mapped from `/net_info` peers only; fully expanding them needs a
v1-compatible PEX build.