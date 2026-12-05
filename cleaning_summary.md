# Phase 2 Data Cleaning Summary

## Input and output

- Input rows: 294754; input unique CAMIS: 31526.
- Raw data download date: 2026-12-05.
- Raw data MD5 checksum: `9ade082bf2ed019af22071afe758e790`.
- `clean_data.R` reads the existing local CSV and verifies this checksum; it does not download or refresh the raw data.
- `inspection_clean.rds` contains cleaned violation-level records with one inspection ID per CAMIS/date/type combination.
- `restaurant_latest.rds` contains one latest eligible graded inspection per CAMIS.
- `violations_latest.rds` contains one row per distinct violation code within each selected inspection.

## Screening counts

# A tibble: 6 × 5
  step                                   rows unique_camis rows_excluded
  <chr>                                 <int>        <int>         <int>
1 Raw data                             294754        31526            NA
2 After exact duplicate removal        294529        31526           225
3 After valid inspection date filter   290379        27376          4150
4 Cycle inspection types                64005        22292        226374
5 Grades A, B, C                        43424        21070         20581
6 Latest eligible inspection per CAMIS  21070        21070         22354
  camis_excluded
           <int>
1             NA
2              0
3           4150
4           5084
5           1222
6              0

## Inspection-level rules

- Inspection ID: CAMIS + inspection date + inspection type, joined with `__`. Missing inspection type is represented as `<NA>` in the ID.
- Duplicate inspection IDs after aggregation: 0.
- The CAMIS/date/type key produced 92645 keys; 73106 keys had multiple violation-level rows, with a maximum of 19 rows per key.
- Grade conflicts: 0 inspection IDs; conflicting non-missing values are set to `NA`.
- Score conflicts: 0 inspection IDs; conflicting non-missing values are set to `NA`.
- Critical Flag conflicts: 59257 inspection IDs; multiple values are retained as `Mixed`.
- `n_violations` counts distinct non-missing violation codes.
- `n_critical_known` counts distinct violation codes known to be Critical; `n_critical_complete` is `NA` when any violation code has a missing Critical Flag.
- `n_critical` is retained as the known Critical count and is `NA` when violation information is missing.
- `has_critical` is `TRUE` when a Critical violation is known, `FALSE` for explicit no-violation or complete non-critical records, and `NA` when the status cannot be determined.
- Explicit no-violation actions are labeled `no_violations_recorded`, separate from missing violation information.

## Latest eligible inspection rules

- Included only `Cycle Inspection / Initial Inspection` and `Cycle Inspection / Re-inspection`.
- Included only grades A, B, and C.
- Same-day eligible ties occurred for 0 CAMIS/date combinations involving 0 inspection rows.
- For same-day ties, Re-inspection is prioritized over Initial Inspection because it is the follow-up inspection; the inspection ID is the final deterministic tie-breaker.
- Final restaurant_latest rows: 21070; unique CAMIS: 21070.
- Eligible inspections excluded as older/non-selected records: 22354; eligible inspections newer than the selected record: 0.

## Violation-level rules

- Duplicate violation-code groups in selected inspections: 0.
- Violation-code groups with conflicting Critical Flag values: 0.
- Duplicate violation codes are collapsed within an inspection; a Critical Flag conflict is retained as `Mixed`, and conflicting descriptions are set to `NA`.

## Validation

# A tibble: 1 × 5
  score_missing n_critical_missing has_critical_missing nta_missing
          <int>              <int>                <int>       <int>
1             0                  0                    0         469
  coordinates_missing_or_invalid
                           <int>
1                            469

Invalid Borough rows converted to `NA`: 278.
# A tibble: 1 × 2
  boro      n
  <chr> <int>
1 0       278

Grade-score validation:
- Expected intervals: A = 0-13; B = 14-27; C = 28 or higher.
# A tibble: 3 × 5
  grade minimum maximum median missing_score
  <chr>   <dbl>   <dbl>  <dbl>         <int>
1 A           0      27     11             0
2 B           7      27     22             0
3 C          24     154     38             0
- Records outside the expected Grade-score intervals: 6; retained without changing Grade or Score.
# A tibble: 6 × 4
  camis    inspection_date grade score
  <chr>    <date>          <chr> <dbl>
1 50018434 2026-03-18      C        24
2 50050528 2024-03-05      A        27
3 50066854 2026-08-31      B         8
4 50105070 2024-11-04      B         7
5 50111494 2026-05-07      B         9
6 50130769 2025-09-10      B         7

Inspection-level violation information:
# A tibble: 3 × 2
  violation_information             n
  <chr>                         <int>
1 violations_recorded           89412
2 no_violations_recorded         2926
3 violation_information_missing   307
Inspection-level Critical status distribution:
# A tibble: 3 × 2
  has_critical     n
  <lgl>        <int>
1 TRUE         71085
2 FALSE        21253
3 NA             307

Restaurant_latest Grade distribution:
# A tibble: 3 × 2
  grade     n
  <chr> <int>
1 A     19053
2 B      1604
3 C       413

Restaurant_latest Inspection Type distribution:
# A tibble: 2 × 2
  inspection_type                           n
  <chr>                                 <int>
1 Cycle Inspection / Initial Inspection 14198
2 Cycle Inspection / Re-inspection       6872

Restaurant_latest Borough distribution:
# A tibble: 6 × 2
  boro              n
  <chr>         <int>
1 Manhattan      8239
2 Brooklyn       5349
3 Queens         4757
4 Bronx          1949
5 Staten Island   756
6 <NA>             20

Restaurant_latest Score summary:
# A tibble: 1 × 3
  min_score max_score missing_score
      <dbl>     <dbl>         <int>
1         0       154             0

Matching summary:
# A tibble: 1 × 6
  restaurant_latest_rows restaurant_latest_unique_camis violations_latest_rows
                   <int>                          <int>                  <int>
1                  21070                          21070                  51449
  violations_latest_unique_inspections restaurant_inspections_with_violations
                                 <int>                                  <int>
1                                20912                                  20912
  latest_inspections_without_violation_rows
                                      <int>
1                                       158

Latest inspections without violation rows:
# A tibble: 1 × 2
  violation_information      n
  <chr>                  <int>
1 no_violations_recorded   158
Missing violation-information inspections entering restaurant_latest: 0.

Critical violation status distribution:
# A tibble: 2 × 2
  has_critical     n
  <lgl>        <int>
1 TRUE         17760
2 FALSE         3310

RDS file sizes:
# A tibble: 3 × 2
  file                            bytes
  <chr>                           <dbl>
1 ./data/inspection_clean.rds  18702721
2 ./data/restaurant_latest.rds  1186453
3 ./data/violations_latest.rds  1502417

Total restaurants: 21070; total inspections: 92645; total violation records: 51449; unique CAMIS in restaurant_latest: 21070.
Inspection date range: 2007-08-10 to 2026-12-02.
## Limitations

- The raw dataset is violation-level, so Grade and Score are repeated across rows and may be missing for non-graded inspections.
- Official Grade and Score may differ after administrative adjudication; Grade-score outliers were retained and reported rather than overwritten.
- The inspection key is based on CAMIS, date, and inspection type; records sharing that key are treated as one inspection.
- Borough values outside the five NYC borough labels were set to `NA`; the underlying restaurants remain available for non-geographic analyses.
- Coordinate validation uses a broad NYC bounding box and does not verify address-level accuracy.
- NTA and coordinates are retained when missing; no geographic boundary files or spatial joins were added in this phase.
