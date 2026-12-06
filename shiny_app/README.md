# Explore Map

This Shiny app uses the shared cleaned datasets in the project `data/` folder.
It implements the Explore Map page. The restaurant comparison page is a
placeholder for a later phase.

From the project root, run:

```r
shiny::runApp("shiny_app")
```

Required packages are `shiny`, `leaflet`, `sf`, `tidyverse`, and `htmltools`.

The app reads `restaurant_latest.rds`, `violations_latest.rds`,
`violation_labels.csv`, and the 2010 NTA GeoJSON using relative paths. It does
not download or modify raw data.
