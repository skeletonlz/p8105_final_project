library(tidyverse)
library(janitor)
library(lubridate)

data_file <- file.path(".", "data", "nyc_restaurant_inspections.csv")
clean_data_file <- file.path(".", "data", "inspection_clean.rds")
restaurant_file <- file.path(".", "data", "restaurant_latest.rds")
violations_file <- file.path(".", "data", "violations_latest.rds")
summary_file <- file.path(".", "cleaning_summary.md")
download_date_file <- file.path(".", "data", "download_date.txt")
checksum_file <- file.path(".", "data", "raw_data_checksum.txt")

if (!file.exists(data_file)) {
  stop("Raw data file is missing. Run download_data.R before cleaning.")
}

current_checksum <- unname(tools::md5sum(data_file))
if (file.exists(checksum_file)) {
  recorded_checksum <- str_trim(readLines(checksum_file, n = 1))
  if (!identical(current_checksum, recorded_checksum)) {
    stop("Raw data checksum does not match data/raw_data_checksum.txt.")
  }
} else {
  writeLines(current_checksum, checksum_file)
}

download_date <- if (file.exists(download_date_file)) {
  str_trim(readLines(download_date_file, n = 1))
} else {
  "Not recorded"
}

raw_data <- read_csv(
  data_file,
  col_types = cols(
    .default = col_character(),
    SCORE = col_double(),
    Latitude = col_double(),
    Longitude = col_double()
  ),
  show_col_types = FALSE
) |>
  clean_names()

raw_rows <- nrow(raw_data)
raw_camis <- n_distinct(raw_data$camis, na.rm = TRUE)
valid_boroughs <- c("Bronx", "Brooklyn", "Manhattan", "Queens", "Staten Island")

standardized <- raw_data |>
  mutate(across(where(is.character), ~ na_if(str_squish(.x), "")))

invalid_borough_values <- standardized |>
  filter(!is.na(boro), !boro %in% valid_boroughs) |>
  count(boro, sort = TRUE)

cleaned <- standardized |>
  mutate(
    boro = if_else(boro %in% valid_boroughs, boro, NA_character_)
  ) |>
  mutate(
    inspection_date = coalesce(
      ymd(str_sub(inspection_date, 1, 10), quiet = TRUE),
      mdy(inspection_date, quiet = TRUE)
    )
  ) |>
  distinct()

distinct_rows <- nrow(cleaned)
distinct_camis <- n_distinct(cleaned$camis, na.rm = TRUE)

cleaned <- cleaned |>
  filter(!is.na(inspection_date), inspection_date != ymd("1900-01-01")) |>
  unite(
    "address",
    building,
    street,
    zipcode,
    sep = " ",
    na.rm = TRUE,
    remove = FALSE
  ) |>
  mutate(address = na_if(str_squish(address), "")) |>
  mutate(
    inspection_id = str_c(
      camis,
      format(inspection_date, "%Y-%m-%d"),
      coalesce(inspection_type, "<NA>"),
      sep = "__"
    ),
    valid_coordinates = !is.na(latitude) &
      !is.na(longitude) &
      between(latitude, 40.49, 40.92) &
      between(longitude, -74.26, -73.70),
    valid_nta = !is.na(nta) & nta != ""
  ) |>
  select(
    camis,
    dba,
    address,
    building,
    street,
    zipcode,
    boro,
    cuisine_description,
    nta,
    latitude,
    longitude,
    inspection_date,
    inspection_type,
    grade,
    score,
    violation_code,
    violation_description,
    critical_flag,
    action,
    valid_coordinates,
    valid_nta,
    inspection_id
  )

valid_date_rows <- nrow(cleaned)
valid_date_camis <- n_distinct(cleaned$camis, na.rm = TRUE)

nonmissing_values <- function(x) {
  sort(unique(x[!is.na(x)]))
}

conflict_counts <- cleaned |>
  group_by(inspection_id) |>
  summarise(
    grade_values = list(nonmissing_values(grade)),
    score_values = list(nonmissing_values(score)),
    critical_values = list(nonmissing_values(critical_flag)),
    .groups = "drop"
  ) |>
  summarise(
    grade_conflicts = sum(map_int(grade_values, length) > 1),
    score_conflicts = sum(map_int(score_values, length) > 1),
    critical_flag_conflicts = sum(map_int(critical_values, length) > 1),
    inspections = n()
  )

summarise_scalar <- function(x) {
  values <- nonmissing_values(x)
  if (length(values) == 1) values else NA_character_
}

summarise_score <- function(x) {
  values <- sort(unique(x[!is.na(x)]))
  if (length(values) == 1) values else NA_real_
}

summarise_flags <- function(x) {
  values <- nonmissing_values(x)
  if (length(values) == 0) NA_character_
  else if (length(values) == 1 && !any(is.na(x))) values
  else "Mixed"
}

violation_status <- cleaned |>
  filter(!is.na(violation_code)) |>
  group_by(inspection_id, violation_code) |>
  summarise(
    has_missing_critical_flag = any(is.na(critical_flag)),
    known_critical = any(critical_flag == "Critical", na.rm = TRUE),
    .groups = "drop"
  ) |>
  group_by(inspection_id) |>
  summarise(
    n_violations = n(),
    n_critical_known = sum(known_critical),
    n_violations_missing_critical_flag = sum(has_missing_critical_flag),
    n_critical_complete = if_else(
      any(has_missing_critical_flag),
      NA_integer_,
      sum(known_critical)
    ),
    .groups = "drop"
  )

inspection_level <- cleaned |>
  group_by(inspection_id, camis, inspection_date, inspection_type) |>
  summarise(
    dba = first(na.omit(dba), default = NA_character_),
    address = first(na.omit(address), default = NA_character_),
    building = first(na.omit(building), default = NA_character_),
    street = first(na.omit(street), default = NA_character_),
    zipcode = first(na.omit(zipcode), default = NA_character_),
    boro = first(na.omit(boro), default = NA_character_),
    cuisine_description = first(na.omit(cuisine_description), default = NA_character_),
    nta = first(na.omit(nta), default = NA_character_),
    latitude = first(na.omit(latitude), default = NA_real_),
    longitude = first(na.omit(longitude), default = NA_real_),
    grade = summarise_scalar(grade),
    score = summarise_score(score),
    critical_flag = summarise_flags(critical_flag),
    action = summarise_scalar(action),
    valid_coordinates = any(valid_coordinates, na.rm = TRUE),
    valid_nta = any(valid_nta, na.rm = TRUE),
    .groups = "drop"
  ) |>
  left_join(violation_status, by = "inspection_id") |>
  mutate(
    violation_information = case_when(
      action == "No violations were recorded at the time of this inspection." ~ "no_violations_recorded",
      !is.na(n_violations) ~ "violations_recorded",
      TRUE ~ "violation_information_missing"
    ),
    n_violations = case_when(
      !is.na(n_violations) ~ n_violations,
      violation_information == "no_violations_recorded" ~ 0L,
      TRUE ~ NA_integer_
    ),
    n_critical_known = case_when(
      violation_information == "violation_information_missing" ~ NA_integer_,
      TRUE ~ coalesce(n_critical_known, 0L)
    ),
    n_critical = n_critical_known,
    has_critical = case_when(
      n_critical_known > 0 ~ TRUE,
      violation_information == "no_violations_recorded" ~ FALSE,
      violation_information == "violations_recorded" & !is.na(n_critical_complete) & n_critical_complete == 0 ~ FALSE,
      TRUE ~ NA
    )
  )

inspection_key_counts <- cleaned |>
  count(camis, inspection_date, inspection_type, name = "n_rows")

inspection_key_summary <- tibble(
  inspection_keys = nrow(inspection_key_counts),
  keys_with_multiple_rows = sum(inspection_key_counts$n_rows > 1),
  max_rows_per_key = max(inspection_key_counts$n_rows)
)

inspection_id_duplicates <- sum(duplicated(inspection_level$inspection_id))

eligible_type <- inspection_level |>
  filter(inspection_type %in% c(
    "Cycle Inspection / Initial Inspection",
    "Cycle Inspection / Re-inspection"
  ))

eligible_grade <- eligible_type |>
  filter(grade %in% c("A", "B", "C"))

same_day_ties <- eligible_grade |>
  count(camis, inspection_date, name = "n_same_day") |>
  filter(n_same_day > 1)

type_priority <- c(
  "Cycle Inspection / Re-inspection" = 1L,
  "Cycle Inspection / Initial Inspection" = 2L
)

restaurant_latest <- eligible_grade |>
  mutate(type_priority = unname(type_priority[inspection_type])) |>
  arrange(camis, desc(inspection_date), type_priority, inspection_id) |>
  group_by(camis) |>
  slice_head(n = 1) |>
  ungroup() |>
  select(-type_priority)

score_grade_summary <- restaurant_latest |>
  group_by(grade) |>
  summarise(
    minimum = min(score, na.rm = TRUE),
    maximum = max(score, na.rm = TRUE),
    median = median(score, na.rm = TRUE),
    missing_score = sum(is.na(score)),
    .groups = "drop"
  )

invalid_score_grade <- restaurant_latest |>
  filter(
    !is.na(score),
    (grade == "A" & (score < 0 | score > 13)) |
      (grade == "B" & (score < 14 | score > 27)) |
      (grade == "C" & score < 28)
  )

eligible_not_selected <- eligible_grade |>
  anti_join(restaurant_latest |> select(inspection_id), by = "inspection_id")

newer_eligible_not_selected <- eligible_grade |>
  select(camis, inspection_date) |>
  left_join(
    restaurant_latest |> select(camis, latest_date = inspection_date),
    by = "camis"
  ) |>
  filter(inspection_date > latest_date)

selected_inspections <- restaurant_latest |>
  select(inspection_id)

violations_latest <- cleaned |>
  semi_join(selected_inspections, by = "inspection_id") |>
  filter(!is.na(violation_code)) |>
  group_by(
    inspection_id,
    camis,
    inspection_date,
    inspection_type,
    violation_code
  ) |>
  summarise(
    dba = first(na.omit(dba), default = NA_character_),
    address = first(na.omit(address), default = NA_character_),
    boro = first(na.omit(boro), default = NA_character_),
    nta = first(na.omit(nta), default = NA_character_),
    latitude = first(na.omit(latitude), default = NA_real_),
    longitude = first(na.omit(longitude), default = NA_real_),
    violation_description = summarise_scalar(violation_description),
    critical_flag = summarise_flags(critical_flag),
    critical_flag_missing = any(is.na(critical_flag)),
    .groups = "drop"
  )

violation_conflicts <- cleaned |>
  semi_join(selected_inspections, by = "inspection_id") |>
  filter(!is.na(violation_code)) |>
  group_by(inspection_id, violation_code) |>
  summarise(
    n_rows = n(),
    n_critical_values = n_distinct(critical_flag, na.rm = TRUE),
    .groups = "drop"
  ) |>
  summarise(
    duplicate_violation_codes = sum(n_rows > 1),
    critical_flag_conflicts = sum(n_critical_values > 1),
    violation_groups = n()
  )

saveRDS(cleaned, clean_data_file)
saveRDS(restaurant_latest, restaurant_file)
saveRDS(violations_latest, violations_file)

screening <- tibble(
  step = c(
    "Raw data",
    "After exact duplicate removal",
    "After valid inspection date filter",
    "Cycle inspection types",
    "Grades A, B, C",
    "Latest eligible inspection per CAMIS"
  ),
  rows = c(
    raw_rows,
    distinct_rows,
    valid_date_rows,
    nrow(eligible_type),
    nrow(eligible_grade),
    nrow(restaurant_latest)
  ),
  unique_camis = c(
    raw_camis,
    distinct_camis,
    valid_date_camis,
    n_distinct(eligible_type$camis, na.rm = TRUE),
    n_distinct(eligible_grade$camis, na.rm = TRUE),
    n_distinct(restaurant_latest$camis, na.rm = TRUE)
  )
) |>
  mutate(
    rows_excluded = lag(rows) - rows,
    camis_excluded = lag(unique_camis) - unique_camis
  )

missing_summary <- restaurant_latest |>
  summarise(
    score_missing = sum(is.na(score)),
    n_critical_missing = sum(is.na(n_critical)),
    has_critical_missing = sum(is.na(has_critical)),
    nta_missing = sum(!valid_nta),
    coordinates_missing_or_invalid = sum(!valid_coordinates),
    .groups = "drop"
  )

matching_summary <- tibble(
  restaurant_latest_rows = nrow(restaurant_latest),
  restaurant_latest_unique_camis = n_distinct(restaurant_latest$camis),
  violations_latest_rows = nrow(violations_latest),
  violations_latest_unique_inspections = n_distinct(violations_latest$inspection_id),
  restaurant_inspections_with_violations = n_distinct(violations_latest$inspection_id),
  latest_inspections_without_violation_rows = sum(!restaurant_latest$inspection_id %in% violations_latest$inspection_id)
)

latest_without_violation_status <- restaurant_latest |>
  filter(!inspection_id %in% violations_latest$inspection_id) |>
  count(violation_information, name = "n")

latest_missing_violation_information <- sum(
  restaurant_latest$violation_information == "violation_information_missing"
)

rds_sizes <- tibble(
  file = c(clean_data_file, restaurant_file, violations_file),
  bytes = file.info(c(clean_data_file, restaurant_file, violations_file))$size
)

summary_lines <- c(
  "# Phase 2 Data Cleaning Summary",
  "",
  "## Input and output",
  "",
  paste0("- Input rows: ", raw_rows, "; input unique CAMIS: ", raw_camis, "."),
  paste0("- Raw data download date: ", download_date, "."),
  paste0("- Raw data MD5 checksum: `", current_checksum, "`."),
  "- `clean_data.R` reads the existing local CSV and verifies this checksum; it does not download or refresh the raw data.",
  "- `inspection_clean.rds` contains cleaned violation-level records with one inspection ID per CAMIS/date/type combination.",
  "- `restaurant_latest.rds` contains one latest eligible graded inspection per CAMIS.",
  "- `violations_latest.rds` contains one row per distinct violation code within each selected inspection.",
  "",
  "## Screening counts",
  "",
  capture.output(print(screening, n = Inf, width = Inf)),
  "",
  "## Inspection-level rules",
  "",
  paste0("- Inspection ID: CAMIS + inspection date + inspection type, joined with `__`. Missing inspection type is represented as `<NA>` in the ID."),
  paste0("- Duplicate inspection IDs after aggregation: ", inspection_id_duplicates, "."),
  paste0("- The CAMIS/date/type key produced ", inspection_key_summary$inspection_keys, " keys; ", inspection_key_summary$keys_with_multiple_rows, " keys had multiple violation-level rows, with a maximum of ", inspection_key_summary$max_rows_per_key, " rows per key."),
  paste0("- Grade conflicts: ", conflict_counts$grade_conflicts, " inspection IDs; conflicting non-missing values are set to `NA`."),
  paste0("- Score conflicts: ", conflict_counts$score_conflicts, " inspection IDs; conflicting non-missing values are set to `NA`."),
  paste0("- Critical Flag conflicts: ", conflict_counts$critical_flag_conflicts, " inspection IDs; multiple values are retained as `Mixed`."),
  "- `n_violations` counts distinct non-missing violation codes.",
  "- `n_critical_known` counts distinct violation codes known to be Critical; `n_critical_complete` is `NA` when any violation code has a missing Critical Flag.",
  "- `n_critical` is retained as the known Critical count and is `NA` when violation information is missing.",
  "- `has_critical` is `TRUE` when a Critical violation is known, `FALSE` for explicit no-violation or complete non-critical records, and `NA` when the status cannot be determined.",
  "- Explicit no-violation actions are labeled `no_violations_recorded`, separate from missing violation information.",
  "",
  "## Latest eligible inspection rules",
  "",
  "- Included only `Cycle Inspection / Initial Inspection` and `Cycle Inspection / Re-inspection`.",
  "- Included only grades A, B, and C.",
  paste0("- Same-day eligible ties occurred for ", nrow(same_day_ties), " CAMIS/date combinations involving ", sum(same_day_ties$n_same_day), " inspection rows."),
  "- For same-day ties, Re-inspection is prioritized over Initial Inspection because it is the follow-up inspection; the inspection ID is the final deterministic tie-breaker.",
  paste0("- Final restaurant_latest rows: ", nrow(restaurant_latest), "; unique CAMIS: ", n_distinct(restaurant_latest$camis), "."),
  paste0("- Eligible inspections excluded as older/non-selected records: ", nrow(eligible_not_selected), "; eligible inspections newer than the selected record: ", nrow(newer_eligible_not_selected), "."),
  "",
  "## Violation-level rules",
  "",
  paste0("- Duplicate violation-code groups in selected inspections: ", violation_conflicts$duplicate_violation_codes, "."),
  paste0("- Violation-code groups with conflicting Critical Flag values: ", violation_conflicts$critical_flag_conflicts, "."),
  "- Duplicate violation codes are collapsed within an inspection; a Critical Flag conflict is retained as `Mixed`, and conflicting descriptions are set to `NA`.",
  "",
  "## Validation",
  "",
  capture.output(print(missing_summary, width = Inf)),
  "",
  paste0("Invalid Borough rows converted to `NA`: ", sum(invalid_borough_values$n), "."),
  capture.output(print(invalid_borough_values, n = Inf, width = Inf)),
  "",
  "Grade-score validation:",
  "- Expected intervals: A = 0-13; B = 14-27; C = 28 or higher.",
  capture.output(print(score_grade_summary, n = Inf, width = Inf)),
  paste0("- Records outside the expected Grade-score intervals: ", nrow(invalid_score_grade), "; retained without changing Grade or Score."),
  capture.output(print(invalid_score_grade |> select(camis, inspection_date, grade, score), n = Inf, width = Inf)),
  "",
  "Inspection-level violation information:",
  capture.output(print(count(inspection_level, violation_information, sort = TRUE), n = Inf, width = Inf)),
  "Inspection-level Critical status distribution:",
  capture.output(print(count(inspection_level, has_critical, sort = TRUE, .drop = FALSE), n = Inf, width = Inf)),
  "",
  "Restaurant_latest Grade distribution:",
  capture.output(print(count(restaurant_latest, grade, sort = TRUE), n = Inf, width = Inf)),
  "",
  "Restaurant_latest Inspection Type distribution:",
  capture.output(print(count(restaurant_latest, inspection_type, sort = TRUE), n = Inf, width = Inf)),
  "",
  "Restaurant_latest Borough distribution:",
  capture.output(print(count(restaurant_latest, boro, sort = TRUE), n = Inf, width = Inf)),
  "",
  "Restaurant_latest Score summary:",
  capture.output(print(summarise(restaurant_latest, min_score = min(score, na.rm = TRUE), max_score = max(score, na.rm = TRUE), missing_score = sum(is.na(score))), width = Inf)),
  "",
  "Matching summary:",
  capture.output(print(matching_summary, width = Inf)),
  "",
  "Latest inspections without violation rows:",
  capture.output(print(latest_without_violation_status, n = Inf, width = Inf)),
  paste0("Missing violation-information inspections entering restaurant_latest: ", latest_missing_violation_information, "."),
  "",
  "Critical violation status distribution:",
  capture.output(print(count(restaurant_latest, has_critical, sort = TRUE), n = Inf, width = Inf)),
  "",
  "RDS file sizes:",
  capture.output(print(rds_sizes, width = Inf)),
  "",
  paste0("Total restaurants: ", nrow(restaurant_latest), "; total inspections: ", n_distinct(inspection_level$inspection_id), "; total violation records: ", nrow(violations_latest), "; unique CAMIS in restaurant_latest: ", n_distinct(restaurant_latest$camis), "."),
  paste0("Inspection date range: ", min(inspection_level$inspection_date), " to ", max(inspection_level$inspection_date), "."),
  "## Limitations",
  "",
  "- The raw dataset is violation-level, so Grade and Score are repeated across rows and may be missing for non-graded inspections.",
  "- Official Grade and Score may differ after administrative adjudication; Grade-score outliers were retained and reported rather than overwritten.",
  "- The inspection key is based on CAMIS, date, and inspection type; records sharing that key are treated as one inspection.",
  "- Borough values outside the five NYC borough labels were set to `NA`; the underlying restaurants remain available for non-geographic analyses.",
  "- Coordinate validation uses a broad NYC bounding box and does not verify address-level accuracy.",
  "- NTA and coordinates are retained when missing; no geographic boundary files or spatial joins were added in this phase."
)

writeLines(summary_lines, summary_file)
cat(paste(summary_lines, collapse = "\n"), "\n")
