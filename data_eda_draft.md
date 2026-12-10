## Data & Exploratory Analysis

### Data Sources

We used the NYC Department of Health and Mental Hygiene (DOHMH) Restaurant
Inspection Results dataset. The dataset is publicly available through
[NYC Open Data](https://data.cityofnewyork.us/d/43nn-pn8j).

An inspection with multiple violations can appear in several rows. The same
inspection grade and score may therefore appear more than once in the raw data.

### Data Collection

We downloaded a CSV snapshot of the dataset on December 5, 2026. The raw
file contained 294,754 rows and 31,526 unique restaurant identifiers (CAMIS).
We used this fixed snapshot throughout the project.

### Data Cleaning

We standardized text and date formats, removed duplicate rows, and excluded
records with missing or invalid inspection dates. We also removed January 1,
1900, because it was used as a placeholder date. We grouped records by
restaurant ID (CAMIS), inspection date, and inspection type so that we could
summarize violations without counting the same inspection score multiple times.

We included only initial cycle inspections and cycle re-inspections with a
letter grade of A, B, or C. For each restaurant, we kept the most recent
inspection that met these criteria. If both inspection types occurred on the
same day, we prioritized the re-inspection because it was the follow-up visit.
During validation, we found six records whose scores fell outside the expected
ranges for their reported grades. We kept the original values for those records.

### Variable Definitions

The table below defines the main variables used in the restaurant-level
analysis.

| Variable | Definition |
| --- | --- |
| `camis` | Unique restaurant identifier. |
| `inspection_date` | Date of the selected inspection. |
| `inspection_type` | Initial cycle inspection or cycle re-inspection. |
| `grade` | Official letter grade (A, B, or C). |
| `score` | Official numerical inspection score. |
| `boro` | New York City borough. |
| `nta` | Neighborhood Tabulation Area code. |
| `n_violations` | Number of distinct violation codes at the inspection. |
| `has_critical` | Whether at least one critical violation was recorded. |

For `has_critical`, `TRUE` indicates at least one known critical violation.
`FALSE` indicates that the available records establish no critical violation.
`NA` indicates that critical status could not be determined.

### Final Analysis Sample

The restaurant-level dataset (`restaurant_latest.rds`) included 21,070
restaurants. Each restaurant contributed its most recent eligible graded
inspection. The selected inspection dates ranged from February 11, 2015,
to December 2, 2026.

The violation-level dataset (`violations_latest.rds`) contained 51,449
violation records from 20,912 of the selected inspections. Each row
represented one distinct violation code within an inspection. The remaining
158 inspections explicitly recorded no violations and were still included
in the restaurant-level dataset.

### Exploratory Analysis

Grade A was the most common grade in the analysis sample. Of the 21,070
restaurants, 19,053 (90.4%) received an A on their selected inspection,
1,604 (7.6%) received a B, and 413 (2.0%) received a C. Because most
restaurants received an A, we also examined how inspection scores and
violations varied among restaurants with the same letter grade.

Inspection scores were concentrated at the lower end of the distribution,
with a small number of much higher scores. The mean score was 11.14, and
the median was 11. Scores ranged from 0 to 154.

![Distribution of scores from each restaurant’s most recent eligible graded inspection.](inspection_scores.png)


Of the 21,070 restaurants in the sample, 21,050 had a valid borough value.
Manhattan had the largest count (8,239), followed by Brooklyn (5,349) and
Queens (4,757). In addition, 20,601 restaurants had both a neighborhood
code and valid coordinates.

Critical violation status was known for all 21,070 restaurants. At least
one critical violation was recorded in the selected inspection for 17,760
restaurants (84.3%).

### Sensitivity Analysis

The dates of the selected inspections varied across restaurants. To see
whether older inspections affected the overall descriptive results, we
restricted the sample to restaurants whose selected inspection took place
between December 5, 2023, and December 5, 2026. This subset included 20,716
restaurants, or 98.3% of the full sample.

In the three-year subset, 90.5% of restaurants received an A, compared
with 90.4% in the full sample. The mean inspection score was 11.15 in the
subset and 11.14 in the full sample, and the median was 11 in both. The
percentage with at least one known critical violation was 84.4% in the
subset and 84.3% in the full sample. These descriptive results changed
little when we excluded older inspections.





