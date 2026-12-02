# Frontend / web UI

Two static pages, no build step. Chrome (top bar, buttons, stats readout, theme
tokens) is shared; page-specific styles stay inline in each page.

## Files

| File | Role |
|---|---|
| `theme.css` | Design tokens + all shared chrome: top bar, brand, tabs, buttons, network select, stats readout, light/dark palettes, mobile top-bar wrap |
| `theme.js` | Theme toggle logic: `system` default, `light`/`dark` override, persisted in `localStorage` key `map-theme`; calls `window.__onThemeChange` on switch (the map page hooks it to swap tile layers) |
| `index.html` | Leaflet map; keeps only map-specific CSS (overlays, zoom, popups, clusters, markers, search, status) |
| `insights.html` | Chart.js dashboards; keeps panel/table/pill/rank CSS and chart colors |

## Design direction

"Instrument panel": solid surfaces (no glass/blur/shadows on chrome), full-mono
typography (IBM Plex Mono), deep-slate dark theme, beacon-amber accent
(`--accent`), dotted separators between stats (the peer-link motif), 4–6 px
radii, lowercase mono labels.

Marker/chart semantics: RPC/good = teal `--good`, archive = coral `--archive`,
peer-only = slate `--peer`. Insight bar charts: ISPs amber, countries teal,
timezones coral. `color-mix()` tints derive pill/badge colors from tokens, so
they follow the theme automatically.

## Layout rules

- Top bar is full-width and solid: absolute overlay on the map page, sticky on
  insights. No centered floating pill.
- Map page overlays stack top-down: top bar → stats readout (left) and search
  (right) → zoom control (below the stats readout, top-left).
- Mobile (≤760 px): the zoom control moves to the bottom-right corner via JS at
  map init (`L.control.zoom({ position: matchMedia('(max-width: 760px)').matches ? 'bottomright' : 'topleft' })`)
  so it never collides with the search field; the status pill moves to the
  bottom-left. The CSV button goes icon-only (`.btn-label` hidden) so the top
  bar control row stays on one line.
- Insights mobile: panels stack in one `minmax(0, 1fr)` column (plain `1fr`
  would size the track to the 700 px rank table's min-content), the rank panel
  stacks vertically, and wide tables scroll inside their wrappers.

## Known constraints

- Chart.js colors are read from computed CSS custom properties at render time
  (Chart.js cannot read CSS vars directly); a theme switch after charts render
  does not recolor existing charts until reload.
- OSM night view is a CSS filter on tiles (`map-dark` class); CARTO tiles swap
  layers instead when `window.BASEMAP_KEY` is set.
