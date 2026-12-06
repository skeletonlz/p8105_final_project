# What's Behind the Grade? Shiny App

This Shiny app uses the shared cleaned datasets in the project `data/` folder.
It implements the Explore Map page and the Compare Restaurants page. The
comparison tool uses server-side searchable restaurant selectors and compares
the selected inspections by inspection ID.

From the project root, run:

```r
shiny::runApp("shiny_app")
```

Required packages are `shiny`, `leaflet`, `sf`, `tidyverse`, and `htmltools`.

The app reads `restaurant_latest.rds`, `violations_latest.rds`,
`violation_labels.csv`, and the 2010 NTA GeoJSON using relative paths. It does
not download or modify raw data. The comparison examples are drawn from the
same shared cleaned datasets and are not a separate data source.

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
