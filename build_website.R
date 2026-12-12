suppressPackageStartupMessages(library(rmarkdown))

project_dir <- normalizePath(getwd())
stage_dir <- tempfile("website_stage_")
candidate_dir <- file.path(project_dir, paste0(".docs_candidate_", Sys.getpid()))
backup_dir <- file.path(project_dir, paste0(".docs_backup_", Sys.getpid()))
dir.create(stage_dir, recursive = TRUE)

must_copy <- function(source, destination) {
  dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
  ok <- file.copy(source, destination, overwrite = TRUE)
  stopifnot(length(ok) == 1, isTRUE(ok), file.exists(destination))
}

source_files <- c("_site.yml", "styles.css", "index.Rmd", "data_methods.Rmd",
                  "interactive_tools.Rmd", "eda.Rmd", "geographic_analysis.Rmd",
                  "within_grade_analysis.Rmd", "violation_analysis.Rmd", "report.Rmd")
data_assets <- c("data/restaurant_latest.rds", "data/violations_latest.rds",
                 "data/violation_labels.csv", "data/geographic/nta_2010_boundaries.geojson")
all_sources <- c(source_files, data_assets)
stopifnot(all(file.exists(file.path(project_dir, all_sources))))

for (path in source_files) must_copy(file.path(project_dir, path), file.path(stage_dir, path))
for (path in data_assets) must_copy(file.path(project_dir, path), file.path(stage_dir, path))

setwd(stage_dir)
render_site()
stage_docs <- file.path(stage_dir, "docs")
for (path in c("data", "shiny_app", "proposal.html", "proposal.md",
               "cleaning_summary.html", "inspection_scores.png")) {
  unlink(file.path(stage_docs, path), recursive = TRUE, force = TRUE)
}

required <- c("index.html", "data_methods.html", "eda.html", "geographic_analysis.html",
              "within_grade_analysis.html", "violation_analysis.html", "interactive_tools.html",
              "report.html", "styles.css")
validate_docs <- function(path) {
  stopifnot(dir.exists(path), all(file.exists(file.path(path, required))))
  files <- list.files(path, recursive = TRUE, all.files = TRUE, full.names = TRUE,
                      include.dirs = TRUE, no.. = TRUE)
  bad <- grepl("(^|/)(\\.|data|shiny_app)(/|$)|\\.(csv|rds)$|proposal|cleaning_summary|credentials|\\.env$|\\.tmp$",
               files, ignore.case = TRUE)
  stopifnot(!any(bad))
  invisible(TRUE)
}
validate_docs(stage_docs)

setwd(project_dir)
unlink(candidate_dir, recursive = TRUE, force = TRUE)
dir.create(candidate_dir, recursive = TRUE)
stage_files <- list.files(stage_docs, recursive = TRUE, full.names = TRUE)
stage_files <- stage_files[!file.info(stage_files)$isdir]
for (path in stage_files) {
  relative <- substring(path, nchar(stage_docs) + 2)
  must_copy(path, file.path(candidate_dir, relative))
}
validate_docs(candidate_dir)

if (dir.exists(file.path(project_dir, "docs"))) {
  stopifnot(file.rename(file.path(project_dir, "docs"), backup_dir))
}
if (!file.rename(candidate_dir, file.path(project_dir, "docs"))) {
  if (dir.exists(backup_dir)) file.rename(backup_dir, file.path(project_dir, "docs"))
  stop("Could not activate the validated website output.")
}
final_ok <- tryCatch({
  validate_docs(file.path(project_dir, "docs"))
  TRUE
}, error = function(e) FALSE)
if (!final_ok) {
  unlink(file.path(project_dir, "docs"), recursive = TRUE, force = TRUE)
  if (dir.exists(backup_dir)) file.rename(backup_dir, file.path(project_dir, "docs"))
  stop("Final docs validation failed; the previous website output was restored.")
}
unlink(backup_dir, recursive = TRUE, force = TRUE)

rmarkdown::render("report.Rmd", output_file = "report.html", envir = new.env())
message("Website built and validated in docs/")
