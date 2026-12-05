library(tidyverse)
library(janitor)
library(lubridate)

data_dir <- file.path(".", "data")
data_file <- file.path(data_dir, "nyc_restaurant_inspections.csv")
download_date_file <- file.path(data_dir, "download_date.txt")
download_url <- "https://data.cityofnewyork.us/api/views/43nn-pn8j/rows.csv?accessType=DOWNLOAD"

dir.create(data_dir, showWarnings = FALSE)

if (!file.exists(data_file)) {
  download.file(download_url, data_file, mode = "wb", method = "libcurl")
  writeLines(as.character(Sys.Date()), download_date_file)
} else if (!file.exists(download_date_file)) {
  writeLines(as.character(Sys.Date()), download_date_file)
}

message("Data file: ", data_file)
message("Download date: ", readLines(download_date_file, n = 1))
