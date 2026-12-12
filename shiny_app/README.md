# What's Behind the Grade? Shiny App

This Shiny app is self-contained for deployment. It uses the cleaned datasets
bundled in `shiny_app/data/` and implements the Explore Map page and the
Compare Restaurants page. The comparison tool uses server-side searchable
restaurant selectors and compares the selected inspections by inspection ID.

From the project root, run:

```r
shiny::runApp("shiny_app")
```

Required packages are `shiny`, `leaflet`, `sf`, `tidyverse`, and `htmltools`.

The app reads `data/restaurant_latest.rds`, `data/violations_latest.rds`,
`data/violation_labels.csv`, and `data/geographic/nta_2010_boundaries.geojson`
using relative paths from the app directory. These files are exact copies of
the repository's cleaned assets, verified by SHA-256 checksums. It does not
download or modify raw data. The comparison examples are drawn from the same
cleaned datasets and are not a separate data source.

For Posit Connect Cloud, deploy `shiny_app/app.R` from the repository's
`main` branch. `manifest.json` records the packages detected from the app and
must remain alongside `app.R`.

The deployed application is available at
https://01a26bb5-9a4c-72a0-c321-fd439a6a4b7f.share.connect.posit.cloud.

The Explore Map shows the full-sample neighborhood prevalence layer, while
the comparison page reports the latest eligible graded inspection for each
selected restaurant. Recorded violations are historical inspection records;
they are not a current safety rating or a food-poisoning probability.

Compare Restaurants provides three deliberately selected illustrative examples
at Grade A scores 5, 6, and 7. Search results retain the restaurant name,
address, Borough, and CAMIS so similarly named locations can be distinguished.
The comparison matrix separates absent codes (`Not recorded`) from present
records without a dictionary label (`Label unavailable`). Full original
violation descriptions remain available below the matrix.
