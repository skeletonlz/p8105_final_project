# What's Behind the Grade?

Columbia University P8105 Final Project, Fall 2026. This project examines NYC restaurant inspection records beyond posted letter grades, with geographic, within-grade and critical-violation analyses.

## Team

Xinying Zou (xz3593), Chen Li (cl4946), Rachel Liu (rl3721), Fan Bu (fb2731), and Yihui Luo (yl6378).

## Website and screencast

- Website source and build output: `index.Rmd`, `_site.yml`, `styles.css`, and `docs/`
- Final report: `report.Rmd` and `report.html`
- Public Shiny application: https://01a26bb5-9a4c-72a0-c321-fd439a6a4b7f.share.connect.posit.cloud
- Screencast: https://youtu.be/mxHfEmf-1Ak
- Repository: https://github.com/skeletonlz/p8105_final_project
- Expected GitHub Pages site: https://skeletonlz.github.io/p8105_final_project/ (deployment not independently verified)

## Data and reproducibility

The fixed data snapshot was downloaded December 5, 2026. The cleaned datasets used by the report are `data/restaurant_latest.rds` and `data/violations_latest.rds`; see `data/README.md` and `cleaning_summary.md` for definitions and the MD5 checksum. Rendering the report or website from these files reproduces the fixed snapshot. Downloading the current NYC Open Data source does not reproduce that historical snapshot.

To rebuild the website safely after installing the required R packages:

```r
source("build_website.R")
```

The script renders from a temporary staging directory, validates the required pages, removes data and application source from the published output, and writes the result to `docs/`. In RStudio, run the script rather than using Build Website directly. From a command line, ensure Pandoc is available in `PATH` or set `RSTUDIO_PANDOC` to the local Pandoc installation.

The configured output directory is `docs/`. The website source includes the final report and the four analysis pages. Do not place raw CSV files, credentials, or temporary data in `docs/`.

## Run the Shiny application locally

Open `shiny_app/app.R` in RStudio or run `shiny::runApp("shiny_app")`. The application includes Explore Map and Compare Restaurants. The deployed application is available at https://01a26bb5-9a4c-72a0-c321-fd439a6a4b7f.share.connect.posit.cloud.
