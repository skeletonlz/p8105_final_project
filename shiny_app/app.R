library(shiny)
library(leaflet)
library(sf)
library(tidyverse)
library(htmltools)

project_root <- normalizePath(if (dir.exists(file.path(getwd(), "data"))) {
  getwd()
} else {
  file.path(getwd(), "..")
}, mustWork = TRUE)
restaurant_latest <- readRDS(file.path(project_root, "data", "restaurant_latest.rds"))
violations_latest <- readRDS(file.path(project_root, "data", "violations_latest.rds"))
violation_labels <- read_csv(file.path(project_root, "data", "violation_labels.csv"),
                             show_col_types = FALSE)
nta_boundaries <- st_read(file.path(project_root, "data", "geographic",
                                     "nta_2010_boundaries.geojson"), quiet = TRUE)

restaurant_latest <- restaurant_latest |>
  mutate(grade = factor(grade, levels = c("A", "B", "C")),
         date_numeric = as.numeric(inspection_date))

marker_data <- restaurant_latest |>
  filter(valid_coordinates, !is.na(latitude), !is.na(longitude))

nta_prevalence <- restaurant_latest |>
  filter(valid_nta, !is.na(has_critical)) |>
  group_by(nta) |>
  summarise(n_restaurants = n(),
            n_critical = sum(has_critical),
            prevalence = mean(has_critical), .groups = "drop")

nta_map <- nta_boundaries |>
  left_join(nta_prevalence, by = c("ntacode" = "nta")) |>
  mutate(map_status = case_when(
    is.na(n_restaurants) ~ "No data",
    n_restaurants < 30 ~ "Below n = 30",
    TRUE ~ "Observed prevalence"),
    fill_value = if_else(map_status == "Observed prevalence", prevalence, NA_real_),
    label = paste0("<strong>", htmlEscape(ntaname), "</strong><br>",
                   htmlEscape(boro_name), "<br>Restaurants: ",
                   if_else(is.na(n_restaurants), "No data", as.character(n_restaurants)),
                   if_else(map_status == "Observed prevalence",
                           paste0("<br>Critical violations: ", n_critical,
                                  "<br>Prevalence: ", scales::percent(prevalence, accuracy = 0.1)),
                           "<br>Not shown as 0%")))

grade_colors <- c(A = "#2C7FB8", B = "#7FCDBB", C = "#D95F02")
grade_palette <- colorFactor(unname(grade_colors), domain = names(grade_colors))
nta_palette <- colorNumeric("viridis", domain = c(0, 1), na.color = "#D9D9D9")

address_text <- function(x) {
  paste(na.omit(c(x$building, x$street, x$zipcode)), collapse = " ")
}

restaurant_popup <- function(x) {
  critical_text <- case_when(
    is.na(x$has_critical) ~ "Unknown",
    x$has_critical ~ "At least one recorded",
    TRUE ~ "None recorded")
  paste0("<strong>", htmlEscape(x$dba), "</strong><br>",
         htmlEscape(address_text(x)), "<br>",
         "Borough: ", htmlEscape(coalesce(x$boro, "Not available")), "<br>",
         "Cuisine: ", htmlEscape(coalesce(x$cuisine_description, "Not available")), "<br>",
         "Grade: ", htmlEscape(x$grade), "<br>",
         "Score: ", x$score, "<br>",
         "Inspection date: ", format(x$inspection_date, "%Y-%m-%d"), "<br>",
         "Known critical violations: ", x$n_critical, "<br>",
         "Critical status: ", critical_text)
}

ui <- navbarPage(
  title = "What's Behind the Grade?", id = "main_nav", inverse = TRUE,
  header = tags$head(tags$style(HTML("body { background: #f4f6f8; color: #243447; } .navbar { background: #17324d; border: 0; border-radius: 0; margin-bottom: 0; } .navbar-brand, .navbar-nav > li > a { color: #ffffff !important; } .navbar-nav > .active > a, .navbar-nav > .active > a:hover { background: #2c7fb8 !important; } .app-shell { padding: 22px 26px 28px; } .summary-card { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 14px 16px; min-height: 86px; margin-bottom: 18px; box-shadow: 0 1px 2px rgba(23,50,77,.05); } .summary-value { font-size: 23px; font-weight: 600; color: #17324d; line-height: 1.2; } .summary-label { color: #5b6770; font-size: 12px; text-transform: uppercase; letter-spacing: .04em; margin-bottom: 7px; } .filter-panel { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 16px; box-shadow: 0 1px 2px rgba(23,50,77,.05); } .filter-panel .form-group { margin-bottom: 14px; } .filter-panel .checkbox { margin-top: 8px; margin-bottom: 8px; } .map-panel { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 8px; box-shadow: 0 1px 2px rgba(23,50,77,.05); } .map-panel .leaflet-container { border-radius: 6px; } .app-note { color: #5b6770; font-size: 12px; margin-top: 14px; } .details-panel { margin-top: 16px; } .restaurant-cluster { background: #5b6770; border: 2px solid #17324d; border-radius: 50%; color: white; text-align: center; font-weight: 700; line-height: 32px; width: 36px !important; height: 36px !important; } @media (max-width: 900px) { .app-shell { padding: 16px; } .summary-card { min-height: 78px; } }"))),
  tabPanel("Explore Map", div(class = "app-shell",
    fluidRow(
      column(3, div(class = "summary-card", div(class = "summary-label", "Matching restaurants"), div(class = "summary-value", textOutput("matching")))),
      column(3, div(class = "summary-card", div(class = "summary-label", "Valid map coordinates"), div(class = "summary-value", textOutput("mapped")))),
      column(3, div(class = "summary-card", div(class = "summary-label", "Recorded critical prevalence"), div(class = "summary-value", textOutput("critical_rate")))),
      column(3, div(class = "summary-card", div(class = "summary-label", "Median score"), div(class = "summary-value", textOutput("median_score"))))
    ),
    fluidRow(
      column(3, div(class = "filter-panel",
        selectInput("boro", "Borough", choices = c("All", sort(unique(na.omit(restaurant_latest$boro)))), selected = "All"),
        checkboxGroupInput("grade", "Letter grade", choices = c("A", "B", "C"), selected = c("A", "B", "C")),
        selectizeInput("cuisine", "Cuisine type", choices = c("All", sort(unique(na.omit(restaurant_latest$cuisine_description)))), selected = "All", options = list(placeholder = "Select cuisine")),
        selectInput("critical", "Critical violation status", choices = c("All", "At least one recorded", "None recorded", "Unknown"), selected = "All"),
        dateInput("start_date", "Start date", value = min(restaurant_latest$inspection_date), min = min(restaurant_latest$inspection_date), max = max(restaurant_latest$inspection_date), format = "yyyy-mm-dd"),
        dateInput("end_date", "End date", value = max(restaurant_latest$inspection_date), min = min(restaurant_latest$inspection_date), max = max(restaurant_latest$inspection_date), format = "yyyy-mm-dd"),
        textInput("search", "Restaurant name or CAMIS", placeholder = "Search..."),
        actionButton("reset", "Reset filters", class = "btn-primary", width = "100%"),
        br(), br(), tags$small("The neighborhood layer uses full-sample prevalence among at least 30 restaurants with known critical status and is not affected by the current restaurant filters."),
        tags$hr(), tags$small("Cluster numbers represent restaurant counts, not letter grades."))),
      column(9, div(class = "map-panel", leafletOutput("map", height = "calc(100vh - 275px)")),
             uiOutput("restaurant_details"),
             tags$p(class = "app-note", "Data snapshot: December 5, 2026. Each restaurant is represented by its latest eligible graded inspection. The selected inspection may not be the restaurant's most recent inspection of any type. Historical records do not establish current restaurant safety, and critical violation prevalence is not a food-poisoning probability."))
    )
  )),
  tabPanel("Compare Restaurants", div(class = "app-shell", h3("Coming soon"), p("The restaurant comparison tool is planned for a later phase.")))
)

server <- function(input, output, session) {
  filtered_restaurants <- reactive({
    data <- restaurant_latest
    if (input$boro != "All") data <- data |> filter(boro == input$boro)
    if (length(input$grade) > 0) data <- data |> filter(as.character(grade) %in% input$grade) else data <- data[0, ]
    if (input$cuisine != "All") data <- data |> filter(cuisine_description == input$cuisine)
    if (input$critical == "At least one recorded") data <- data |> filter(has_critical %in% TRUE)
    if (input$critical == "None recorded") data <- data |> filter(has_critical %in% FALSE)
    if (input$critical == "Unknown") data <- data |> filter(is.na(has_critical))
    start_date <- if (length(input$start_date)) as.Date(input$start_date) else min(restaurant_latest$inspection_date)
    end_date <- if (length(input$end_date)) as.Date(input$end_date) else max(restaurant_latest$inspection_date)
    data <- data |> filter(inspection_date >= start_date, inspection_date <= end_date)
    if (nzchar(trimws(input$search))) {
      term <- regex(trimws(input$search), ignore_case = TRUE)
      data <- data |> filter(str_detect(dba, term) | str_detect(camis, fixed(trimws(input$search), ignore_case = TRUE)))
    }
    data
  })

  output$matching <- renderText(format(nrow(filtered_restaurants()), big.mark = ","))
  output$mapped <- renderText(format(sum(filtered_restaurants()$valid_coordinates, na.rm = TRUE), big.mark = ","))
  output$critical_rate <- renderText({
    data <- filtered_restaurants()
    if (!any(!is.na(data$has_critical))) return("Not available")
    scales::percent(mean(data$has_critical, na.rm = TRUE), accuracy = 0.1)
  })
  output$median_score <- renderText({
    data <- filtered_restaurants()
    if (!nrow(data)) return("Not available")
    format(round(median(data$score, na.rm = TRUE), 1), trim = TRUE)
  })

  output$map <- renderLeaflet({
    leaflet(options = leafletOptions(preferCanvas = TRUE)) |>
      addTiles(attribution = "&copy; OpenStreetMap contributors") |>
      fitBounds(lng1 = -74.30, lat1 = 40.45, lng2 = -73.65, lat2 = 40.95) |>
      addPolygons(data = nta_map, group = "Neighborhood prevalence",
                  fillColor = ~ ifelse(map_status == "Observed prevalence", nta_palette(fill_value), "#D9D9D9"),
                  fillOpacity = 0.65, color = "#FFFFFF", weight = 1,
                  popup = ~ label, highlightOptions = highlightOptions(weight = 2, bringToFront = TRUE)) |>
      addLegend("bottomright", colors = unname(grade_colors), labels = names(grade_colors), title = "Letter grade", opacity = 1, group = "Restaurant locations") |>
      addLegend("bottomleft", pal = nta_palette, values = c(0, 0.25, 0.5, 0.75, 1),
                labFormat = labelFormat(transform = function(x) x * 100, suffix = "%"),
                title = "Neighborhood Prevalence (Full Sample)<br><small>Gray = no data or n &lt; 30</small>",
                opacity = 0.8, group = "Neighborhood prevalence") |>
      addLayersControl(overlayGroups = c("Restaurant locations", "Neighborhood prevalence"),
                       options = layersControlOptions(collapsed = FALSE)) |>
      hideGroup("Neighborhood prevalence")
  })

  observe({
    data <- filtered_restaurants() |> filter(valid_coordinates, !is.na(latitude), !is.na(longitude))
    proxy <- leafletProxy("map") |> clearGroup("Restaurant locations")
    if (nrow(data)) {
      popups <- map_chr(seq_len(nrow(data)), ~ restaurant_popup(data[.x, ]))
      proxy <- proxy |> addCircleMarkers(data = data, group = "Restaurant locations",
                                lng = ~longitude, lat = ~latitude, layerId = ~inspection_id,
                                radius = 5, stroke = TRUE, weight = 1, color = "white",
                                fillColor = ~grade_palette(as.character(grade)), fillOpacity = 0.85,
                                clusterOptions = markerClusterOptions(
                                  maxClusterRadius = 45,
                                  iconCreateFunction = JS("function(cluster) { return new L.DivIcon({ html: '<div>' + cluster.getChildCount() + '</div>', className: 'restaurant-cluster', iconSize: new L.Point(36, 36) }); }")),
                                popup = popups)
      if (input$boro != "All" && !nzchar(trimws(input$search))) {
        proxy |> fitBounds(lng1 = min(data$longitude), lat1 = min(data$latitude),
                           lng2 = max(data$longitude), lat2 = max(data$latitude))
      } else if (nzchar(trimws(input$search)) && nrow(data) <= 25) {
        proxy |> fitBounds(lng1 = min(data$longitude), lat1 = min(data$latitude),
                           lng2 = max(data$longitude), lat2 = max(data$latitude))
      }
    } else {
      if (nrow(filtered_restaurants())) {
        showNotification("Matching restaurants do not have valid map coordinates.", type = "message", id = "empty_map")
      } else {
        showNotification("No restaurants match the current filters.", type = "message", id = "empty_map")
      }
    }
    if (length(input$start_date) && length(input$end_date) &&
        as.Date(input$start_date) > as.Date(input$end_date)) {
      showNotification("Start date must be on or before end date.", type = "warning", id = "invalid_dates")
    }
  })

  observeEvent(input$map_marker_click, {
    click <- input$map_marker_click
    selected <- restaurant_latest |> filter(inspection_id == click$id)
    if (!nrow(selected)) return()
    details <- violations_latest |> filter(inspection_id == selected$inspection_id) |>
      left_join(violation_labels, by = "violation_code") |>
      transmute(code = violation_code, label = short_label, description = violation_description,
                critical = critical_flag)
    output$restaurant_details <- renderUI({
      tags$div(class = "well details-panel", h4(htmlEscape(selected$dba)),
               p(strong("CAMIS: "), htmlEscape(selected$camis), br(),
                 strong("Address: "), htmlEscape(address_text(selected)), br(),
                 strong("Borough: "), htmlEscape(coalesce(selected$boro, "Not available")), br(),
                 strong("Cuisine: "), htmlEscape(coalesce(selected$cuisine_description, "Not available")), br(),
                 strong("Grade: "), htmlEscape(selected$grade), " | ",
                 strong("Score: "), selected$score, " | ",
                 strong("Inspection date: "), format(selected$inspection_date, "%Y-%m-%d"), br(),
                 strong("Inspection ID: "), htmlEscape(selected$inspection_id), br(),
                 strong("Known critical violations: "), selected$n_critical, " | ",
                 strong("Critical status: "), restaurant_popup(selected) |> str_extract("Critical status: .*$"), br(),
                 br(), strong("Violations recorded for this inspection:")),
               if (nrow(details)) tableOutput("violation_table") else p("No violation rows recorded."))
    })
    output$violation_table <- renderTable({
      details |> mutate(description = htmlEscape(description), label = htmlEscape(label))
    }, striped = TRUE, bordered = FALSE, hover = TRUE, sanitize.text.function = identity)
  })

  observeEvent(input$reset, {
    updateSelectInput(session, "boro", selected = "All")
    updateCheckboxGroupInput(session, "grade", selected = c("A", "B", "C"))
    updateSelectizeInput(session, "cuisine", selected = "All")
    updateSelectInput(session, "critical", selected = "All")
    updateDateInput(session, "start_date", value = format(min(restaurant_latest$inspection_date), "%Y-%m-%d"))
    updateDateInput(session, "end_date", value = format(max(restaurant_latest$inspection_date), "%Y-%m-%d"))
    updateTextInput(session, "search", value = "")
    output$restaurant_details <- renderUI(NULL)
    leafletProxy("map") |>
      showGroup("Restaurant locations") |>
      hideGroup("Neighborhood prevalence") |>
      fitBounds(lng1 = -74.30, lat1 = 40.45, lng2 = -73.65, lat2 = 40.95)
  })
}

shinyApp(ui, server)
