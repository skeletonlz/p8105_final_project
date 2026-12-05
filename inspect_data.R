library(tidyverse)
library(janitor)
library(lubridate)

data_file <- file.path(".", "data", "nyc_restaurant_inspections.csv")
report_file <- file.path(".", "data", "inspection_report.txt")

inspection_data <- read_csv(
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

inspection_date_text <- as.character(inspection_data$inspection_date)
inspection_dates <- ymd(str_sub(inspection_date_text, 1, 10), quiet = TRUE)
inspection_dates[is.na(inspection_dates)] <- mdy(
  inspection_date_text[is.na(inspection_dates)],
  quiet = TRUE
)

valid_date <- !is.na(inspection_dates)
placeholder_date <- valid_date & year(inspection_dates) == 1900
invalid_date <- !is.na(inspection_date_text) & inspection_date_text != "" & !valid_date

date_format <- case_when(
  is.na(inspection_date_text) | inspection_date_text == "" ~ "<NA>",
  str_detect(inspection_date_text, "^\\d{2}/\\d{2}/\\d{4}$") ~ "MM/DD/YYYY",
  str_detect(inspection_date_text, "^\\d{4}-\\d{2}-\\d{2}") ~ "YYYY-MM-DD or ISO timestamp",
  TRUE ~ "Other"
)

latitude <- suppressWarnings(as.numeric(inspection_data$latitude))
longitude <- suppressWarnings(as.numeric(inspection_data$longitude))
value_distribution <- function(data, variable) {
  data |>
    count({{ variable }}, sort = TRUE, name = "n") |>
    mutate(value = coalesce(as.character({{ variable }}), "<NA>")) |>
    select(value, n)
}

variable_types <- tibble(
  variable = names(inspection_data),
  type = map_chr(inspection_data, ~ paste(class(.x), collapse = ", "))
)

missing_values <- tibble(
  variable = names(inspection_data),
  missing_n = map_int(inspection_data, ~ sum(is.na(.x) | as.character(.x) == "")),
  missing_percent = map_dbl(inspection_data, ~ mean(is.na(.x) | as.character(.x) == "") * 100)
) |>
  arrange(desc(missing_n))

invalid_latitude <- is.na(latitude) | !between(latitude, -90, 90)
invalid_longitude <- is.na(longitude) | !between(longitude, -180, 180)

report_lines <- c(
  paste("Rows:", nrow(inspection_data)),
  paste("Columns:", ncol(inspection_data)),
  paste("Unique CAMIS:", n_distinct(inspection_data$camis, na.rm = TRUE)),
  "",
  "Variable types:",
  capture.output(print(variable_types, n = Inf, width = Inf)),
  "",
  "Inspection date format distribution:",
  capture.output(print(count(tibble(format = date_format), format, sort = TRUE), n = Inf, width = Inf)),
  paste("Inspection date range, including placeholders:", min(inspection_dates, na.rm = TRUE), "to", max(inspection_dates, na.rm = TRUE)),
  paste("Inspection date range, excluding 1900 placeholders:", min(inspection_dates[!placeholder_date], na.rm = TRUE), "to", max(inspection_dates[!placeholder_date], na.rm = TRUE)),
  paste("Placeholder inspection dates:", sum(placeholder_date)),
  paste("Invalid inspection dates:", sum(invalid_date)),
  "",
  "Grade distribution:",
  capture.output(print(value_distribution(inspection_data, grade), n = Inf, width = Inf)),
  "",
  "Inspection type distribution:",
  capture.output(print(value_distribution(inspection_data, inspection_type), n = Inf, width = Inf)),
  "",
  "Critical flag distribution:",
  capture.output(print(value_distribution(inspection_data, critical_flag), n = Inf, width = Inf)),
  "",
  "Action distribution:",
  capture.output(print(as.data.frame(value_distribution(inspection_data, action)), row.names = FALSE)),
  "",
  "Missing values:",
  capture.output(print(missing_values, n = Inf, width = Inf)),
  "",
  paste("Duplicate rows:", sum(duplicated(inspection_data))),
  paste("Missing or invalid latitude:", sum(invalid_latitude)),
  paste("Missing or invalid longitude:", sum(invalid_longitude)),
  "",
  "NTA distribution:",
  capture.output(print(value_distribution(inspection_data, nta), n = Inf, width = Inf))
)

writeLines(report_lines, report_file)
cat(paste(report_lines, collapse = "\n"), "\n")
