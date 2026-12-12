# What's Behind the Grade?

Understanding NYC Restaurant Inspection Records Beyond Letter Grades

Columbia University — P8105 Final Project, Fall 2026.

This project examines what becomes visible beyond a restaurant's posted letter grade. We study geographic differences in recorded critical violations, variation among restaurants with the same grade and score, and the most common recorded critical violation types. The analysis uses one selected eligible graded inspection per restaurant and describes historical inspection records; it does not measure current restaurant safety or food-poisoning probability.

## Quick Links

- [Project Website](https://skeletonlz.github.io/p8105_final_project/)
- [Final Research Report](https://skeletonlz.github.io/p8105_final_project/report.html)
- [Interactive Shiny Application](https://01a26bb5-9a4c-72a0-c321-fd439a6a4b7f.share.connect.posit.cloud)
- [Project Screencast](https://youtu.be/mxHfEmf-1Ak)
- [GitHub Repository](https://github.com/skeletonlz/p8105_final_project)

## Project Overview

The final analysis includes 21,070 restaurants, 84.3% recorded critical violation prevalence among restaurants with known status, and 43 distinct recorded critical violation codes. The project includes:

- Borough and neighborhood analysis of recorded critical violation prevalence (RQ1).
- Within-grade and same-score comparisons of inspection findings (RQ2).
- Critical violation type analysis and geographic patterns (RQ3).
- Two consumer-facing tools: Explore Map and Compare Restaurants.

## Repository Guide

| Category | File or directory | Purpose |
|---|---|---|
| Research and planning | [proposal.Rmd](proposal.Rmd) | Reproducible project proposal source |
| Research and planning | [proposal.md](proposal.md) | Rendered proposal document |
| Data acquisition and cleaning | [download_data.R](download_data.R) | Downloads the official NYC Open Data source |
| Data acquisition and cleaning | [inspect_data.R](inspect_data.R) | Performs preliminary data inspection |
| Data acquisition and cleaning | [clean_data.R](clean_data.R) | Reproducible cleaning and dataset construction |
| Data acquisition and cleaning | [cleaning_summary.md](cleaning_summary.md) | Cleaning decisions, validation results and limitations |
| Data acquisition and cleaning | [data/](data/) | Fixed cleaned datasets, metadata, checksum files and geographic source documentation |
| Statistical analysis | [eda.Rmd](eda.Rmd) | Exploratory data analysis |
| Statistical analysis | [geographic_analysis.Rmd](geographic_analysis.Rmd) | RQ1 geographic analysis |
| Statistical analysis | [within_grade_analysis.Rmd](within_grade_analysis.Rmd) | RQ2 within-grade analysis |
| Statistical analysis | [violation_analysis.Rmd](violation_analysis.Rmd) | RQ3 critical violation type analysis |
| Final report | [report.Rmd](report.Rmd) | Reproducible final report source |
| Final report | [Published final report](https://skeletonlz.github.io/p8105_final_project/report.html) | Public rendered report |
| Website | [index.Rmd](index.Rmd) | Website homepage source |
| Website | [data_methods.Rmd](data_methods.Rmd) | Website data and methods page source |
| Website | [interactive_tools.Rmd](interactive_tools.Rmd) | Website interactive tools page source |
| Website | [_site.yml](_site.yml) | Website page order and navigation |
| Website | [styles.css](styles.css) | Shared website styling |
| Website | [build_website.R](build_website.R) | Safe reproducible website build script |
| Website | [docs/](docs/) | Generated website pages and assets |
| Interactive application | [shiny_app/app.R](shiny_app/app.R) | Shiny application source |
| Interactive application | [shiny_app/manifest.json](shiny_app/manifest.json) | Posit Connect Cloud dependency manifest |
| Interactive application | [shiny_app/README.md](shiny_app/README.md) | Shiny setup and deployment notes |
| Interactive application | [shiny_app/QA_report.md](shiny_app/QA_report.md) | Application quality assurance record |
| Interactive application | [shiny_app/data/](shiny_app/data/) | Self-contained deployment data assets |

The Rmd files and scripts are the reproducible sources. The `docs/` directory contains generated website pages and assets. The duplicate files in `shiny_app/data/` are intentional exact copies of the cleaned data and geographic assets required for self-contained Posit Connect Cloud deployment.

## Data Source and Reproducibility

The primary source is the official [NYC DOHMH Restaurant Inspection Results dataset](https://data.cityofnewyork.us/d/43nn-pn8j). The analysis uses a fixed data snapshot downloaded on December 5, 2026. Supporting materials include:

- `data/restaurant_latest.rds`: one selected eligible graded inspection per CAMIS.
- `data/violations_latest.rds`: violation-level records for those selected inspections.
- `data/violation_labels.csv`: the critical violation label dictionary.
- `data/geographic/nta_2010_boundaries.geojson`: the matched 2010 NTA boundary file.
- [data/README.md](data/README.md), [cleaning_summary.md](cleaning_summary.md), [data/raw_data_checksum.txt](data/raw_data_checksum.txt) and [data/download_date.txt](data/download_date.txt): definitions, cleaning documentation, checksum and download-date records.

The committed cleaned datasets reproduce the fixed statistical analyses. The original cleaning workflow is documented in [download_data.R](download_data.R) and [clean_data.R](clean_data.R), but the historical raw CSV is not committed to GitHub. The local raw CSV, when available, is ignored by Git. Downloading the current live NYC Open Data dataset will not reproduce the December 5, 2026 snapshot exactly.

## Required R Packages

The direct project dependencies are `tidyverse`, `janitor`, `lubridate`, `scales`, `knitr`, `rmarkdown`, `sf`, `leaflet`, `shiny`, and `htmltools`. The deployment manifest records the full installed dependency set for the Shiny application.

Install the direct packages with:

```r
install.packages(c(
  "tidyverse", "janitor", "lubridate", "scales", "knitr", "rmarkdown",
  "sf", "leaflet", "shiny", "htmltools"
))
```

`rsconnect` is needed to regenerate the deployment manifest, but is not an application runtime dependency. Website rendering requires Pandoc. `sf` may also require system geospatial libraries such as GDAL, GEOS and PROJ, depending on the operating system.

## Reproduce the Final Report

From the repository root, render the report with:

```r
rmarkdown::render("report.Rmd", output_file = "report.html", envir = new.env())
```

The report reads the fixed cleaned datasets and does not download current data or rerun the cleaning workflow.

## Rebuild the Website

Use the safe build script from the repository root:

```r
source("build_website.R")
```

From a shell, the equivalent command is:

```bash
Rscript build_website.R
```

The script renders from a temporary staging directory, validates required pages and assets, excludes raw data and application source from the public output, and writes the generated website to `docs/`. In RStudio, run the script rather than calling `render_site()` directly.

## Run the Shiny Application Locally

From an R session started in the repository root:

```r
shiny::runApp("shiny_app")
```

Explore Map provides restaurant locations, filters, inspection details and the full-sample neighborhood prevalence layer. Compare Restaurants provides searchable two-restaurant comparisons, including grades, scores, recorded critical codes, shared and unique codes, and original violation descriptions. The [public Shiny application](https://01a26bb5-9a4c-72a0-c321-fd439a6a4b7f.share.connect.posit.cloud) hosts both tools.

## Team Members

- Xinying Zou (xz3593)
- Chen Li (cl4946)
- Rachel Liu (rl3721)
- Fan Bu (fb2731)
- Yihui Luo (yl6378)
