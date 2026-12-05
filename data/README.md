# Cleaned Restaurant Inspection Data

These files were created from the NYC DOHMH Restaurant Inspection Results dataset:
<https://data.cityofnewyork.us/d/43nn-pn8j>.

The files are based on the local raw-data snapshot downloaded on **2026-12-05**.
The raw CSV MD5 checksum is `9ade082bf2ed019af22071afe758e790`.
All group members should use these cleaned files for the project instead of
downloading the current dataset again.

## Files

### `restaurant_latest.rds`

Observation unit: one restaurant (one CAMIS) and its most recent eligible
graded inspection.

The eligible inspections are limited to `Cycle Inspection / Initial Inspection`
and `Cycle Inspection / Re-inspection` with Grade A, B, or C. If a restaurant
has multiple eligible inspections on the same date, Re-inspection is prioritized
over Initial Inspection.

Important variables include:

- `camis`: restaurant identifier.
- `dba`: restaurant name.
- `address`, `building`, `street`, `zipcode`: restaurant address fields.
- `boro`, `cuisine_description`, `nta`: borough, cuisine, and neighborhood code.
- `latitude`, `longitude`: inspection location.
- `inspection_date`, `inspection_type`: selected inspection date and type.
- `grade`, `score`: official inspection grade and score.
- `n_violations`: number of distinct violation codes.
- `n_critical_known`: number of violation codes known to be Critical.
- `n_critical_complete`: Critical count when every violation has a non-missing Critical Flag; otherwise `NA`.
- `n_critical`: known Critical count, or `NA` when violation information is missing.
- `has_critical`: `TRUE`, `FALSE`, or `NA` according to the available violation information.
- `violation_information`: `violations_recorded`, `no_violations_recorded`, or `violation_information_missing`.
- `valid_coordinates`, `valid_nta`: geographic validity indicators.

### `violations_latest.rds`

Observation unit: one distinct violation code within a selected latest
inspection. It contains the violation code and description, Critical Flag,
restaurant and inspection identifiers, date, type, and geographic variables.
Duplicate violation codes within an inspection were collapsed. Conflicting
Critical Flag values are retained as `Mixed`; missing Critical Flags are also
identified by `critical_flag_missing`.

## Importing the data

Run these commands from the project root:

```r
restaurant_latest <- readRDS("data/restaurant_latest.rds")
violations_latest <- readRDS("data/violations_latest.rds")
```

`restaurant_latest` contains 21,070 unique CAMIS values. Missing NTA or
coordinates do not remove a restaurant. Invalid borough values are stored as
`NA`, and such restaurants remain available for non-geographic analyses.
Explicit no-violation inspections are kept separate from inspections where
violation information is missing. Unknown Critical status is not converted to
`FALSE` or zero.

## Re-running the cleaning workflow

The cleaning script uses the existing local raw CSV and verifies its checksum;
it does not download a new dataset. From the project root, run:

```bash
Rscript clean_data.R
```

This recreates `inspection_clean.rds`, `restaurant_latest.rds`,
`violations_latest.rds`, and the project-level `cleaning_summary.md`.
Do not run `download_data.R` when reproducing these files unless a new data
snapshot is intentionally being created and documented.

The raw CSV, `inspection_clean.rds`, and other non-shared RDS files are ignored
by Git. Only `restaurant_latest.rds` and `violations_latest.rds` are intended
to be shared as cleaned datasets.
