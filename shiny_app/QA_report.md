# Interactive Map Final QA Report

QA was performed on the Explore Map application using the repository's cleaned
datasets and the local Shiny app. No cleaned data or analysis files were
modified.

| Test item | Expected result | Actual result | Status |
|---|---|---|---|
| Default restaurant count | 21,070 | 21,070 | PASS |
| Default valid coordinates | 20,601 | 20,601 | PASS |
| Default critical prevalence | 84.3% | 84.3% | PASS |
| Default median score | 11 | 11 | PASS |
| Default layer state | Restaurants on; neighborhood off | Confirmed in browser | PASS |
| Default grade filters | A, B, and C selected | Confirmed in browser | PASS |
| Initial NYC extent | All five boroughs visible | NYC bounds applied and confirmed | PASS |
| Basemap | Key-free street basemap with attribution | OpenStreetMap tiles, roads and place labels visible; no API-key watermark | PASS |
| Horizontal navigation | Explore Map and Compare Restaurants at top | Confirmed in browser | PASS |
| Summary card layout | Four equal summary cards | Confirmed; responsive stacking observed on narrow viewport | PASS |
| Manhattan filter | 8,239 restaurants, 8,051 coordinates, 83.6% prevalence | Confirmed in browser | PASS |
| Grade counts | A 19,053; B 1,604; C 413 | Confirmed by independent R calculation | PASS |
| Critical status counts | At least one 17,760; none 3,310 | Confirmed by independent R calculation | PASS |
| Recent-date filter | 20,716 restaurants from 2023-12-05 | Confirmed by independent R calculation; browser date entry was not completed reliably through the available UI automation | NOT TESTED |
| Borough statistics | Match RQ1 denominators and prevalence | Bronx, Brooklyn, Manhattan, Queens, and Staten Island recalculated and matched | PASS |
| NTA layer definition | 2010 boundaries, 193 matched codes, n >= 30 | 195 polygons loaded; 161 neighborhoods meet threshold; full-sample layer | PASS |
| Neighborhood default state | Hidden until selected | Confirmed in browser | PASS |
| Neighborhood legend | Percent labels and gray missing-data explanation | Percent legend and “Gray = no data or n < 30” displayed | PASS |
| Layer persistence during filtering | User layer choices retained | Marker updates use `clearGroup`/`addCircleMarkers`; no layer reset in ordinary filter observer | PASS |
| Reset layer behavior | Restore clear default state | Reset restores restaurant layer, hides neighborhood layer, and returns NYC extent | PASS |
| Empty search | Friendly zero-result state | Confirmed in browser with a nonexistent search term | PASS |
| Marker clustering | Cluster counts distinct from grade colors | Gray clusters with restaurant-count note displayed | PASS |
| Restaurant detail matching | Selected inspection details and violations match | Browser click verified CAMIS, inspection ID, date, grade, score, critical count, codes, labels, and descriptions | PASS |
| Violation join cardinality | No row increase or loss | 51,449 rows before and after label join | PASS |
| CAMIS uniqueness | One restaurant row per CAMIS | 21,070 rows and 21,070 unique CAMIS | PASS |
| Startup stability | No reactive initialization error | Empty date inputs are guarded; app launched without the prior date-filter error | PASS |
| Startup response | Local app responds promptly | HTTP 200 in approximately 0.07 seconds after startup | PASS |
| Data loading performance | Load data once at startup | RDS load benchmark approximately 0.16 seconds | PASS |
| Cuisine selection | Cuisine filter changes matching restaurants | Chinese cuisine selected in browser; summary updated to 1,665 restaurants | PASS |
| Critical-status selection | Critical status filter changes matching restaurants | At least one recorded selected in browser; summary updated to 1,486 restaurants under the active cuisine filter | PASS |
| CAMIS search | Exact CAMIS returns the matching restaurant | CAMIS `30075445` returned one restaurant and one valid coordinate | PASS |
| Restaurant-name search | Case-insensitive name search returns matching records | `MORRIS PARK` returned three records | PASS |
| Combined filters | Borough + Grade + Cuisine + Critical status compose | Manhattan + Grade A + Chinese + at least one recorded returned 249 restaurants | PASS |
| Layer persistence after filter changes | User-selected layer remains selected | Neighborhood layer remained checked after reset/toggle and search interaction | PASS |
| Reset Filters | Restore all defaults and default layer state | Restored 21,070, 20,601, 84.3%, median 11; restaurant layer on and neighborhood layer off | PASS |
| Neighborhood legend | Full-sample label and percentage ticks | Browser displayed “Neighborhood Prevalence (Full Sample)” and 0%, 20%, 40%, 60%, 80%, 100% | PASS |
| Mobile viewport | 390 x 844 responsive layout | Mobile-sized browser view observed with stacked cards and usable controls | PASS |
| Desktop viewport | 1440 x 900 | Exact 1440 x 900 viewport was not available through the current browser-control surface | NOT TESTED |
| Tablet viewport | 768 x 1024 | Exact 768 x 1024 viewport was not available through the current browser-control surface | NOT TESTED |
| Browser console | No JavaScript errors | Browser console logs were not exposed by the current browser-control surface; no visible browser error appeared | NOT TESTED |

## Issues identified and fixes applied

1. The neighborhood legend displayed decimal values such as `0.0` and `0.2`.
   The legend now displays percentages from 0% to 100% and is explicitly
   labeled `Neighborhood Prevalence (Full Sample)`.
2. The app could emit a reactive filter error while date inputs were briefly
   empty during Shiny initialization. Empty inputs now fall back to the data
   date range safely.
3. Reset Filters previously reset only the filters. It now also restores the
   default layer state and NYC map extent.
4. Borough and small search results now trigger a targeted map fit without
   changing the map extent for ordinary grade, cuisine, or critical-status
   filters.
5. Matching restaurants without valid coordinates now receive a distinct
   friendly notification from the zero-match state.
6. Reset now sends ISO-formatted date strings so both date fields remain
   populated after reset; date comparison notifications also guard against
   empty initialization values.

## Reproducibility and deployment notes

The app reads all data with relative paths from the project root or the
`shiny_app` directory. Required packages are `shiny`, `leaflet`, `sf`,
`tidyverse`, and `htmltools`. Required repository files are the two cleaned RDS
files, `data/violation_labels.csv`, and the 2010 NTA GeoJSON. No credentials,
API keys, or raw CSV files are used. A future hosted deployment should bundle
these repository files and install the listed packages; the current app has
not been deployed externally.

## Remaining limitations

The Compare Restaurants tab remains a placeholder. Exact 1440 x 900 and
768 x 1024 viewport tests, browser console inspection, and a fully committed
date-picker interaction were not completed with the available browser-control
surface. The neighborhood layer intentionally remains full-sample and does not
change with restaurant filters.

The approximately 0.07-second HTTP response previously measured is only the
local HTML response time. It is not the complete browser map-loading time,
which also includes Shiny initialization, Leaflet rendering, marker clustering,
and OpenStreetMap tile requests.
