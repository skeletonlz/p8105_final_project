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

comparison_labels <- restaurant_latest |>
  mutate(label = paste0(dba, " | ", pmap_chr(list(building, street, zipcode),
                                             ~ paste(na.omit(c(..1, ..2, ..3)), collapse = " ")), " | ",
                        coalesce(boro, "Borough unavailable"), " | CAMIS ", camis)) |>
  pull(label)
comparison_choices <- setNames(restaurant_latest$camis, comparison_labels)

comparison_violations <- function(inspection_id) {
  violations_latest |>
    filter(inspection_id == !!inspection_id) |>
    left_join(violation_labels, by = "violation_code") |>
    transmute(violation_code, critical_flag, short_label,
              violation_description)
}

violation_severity <- function(x) {
  case_when(is.na(x) ~ "Unknown / Unavailable", x == "Critical" ~ "Critical",
            TRUE ~ "Non-critical")
}

violation_type <- function(label, description) {
  case_when(!is.na(label) ~ label,
            !is.na(description) ~ "Label unavailable",
            TRUE ~ "Unknown / Unavailable")
}

critical_status_label <- function(x) {
  if (is.na(x)) "Unknown" else if (x) "At least one recorded" else "None recorded"
}

comparison_card <- function(x, number) {
  tags$div(class = "comparison-card", h3(paste0("Restaurant ", number)),
           h4(class = "restaurant-name", htmlEscape(x$dba)),
           tags$div(class = "comparison-highlight",
                    tags$div(tags$span(class = "comparison-label", "Grade"), tags$strong(class = paste0("grade-value grade-", x$grade), htmlEscape(x$grade))),
                    tags$div(tags$span(class = "comparison-label", "Score"), tags$strong(class = "metric-value", x$score)),
                    tags$div(tags$span(class = "comparison-label", "Recorded critical codes"), tags$strong(class = "metric-value", if_else(is.na(x$n_critical), "Unknown", as.character(x$n_critical)))),
                    tags$div(tags$span(class = "comparison-label", "Inspection date"), tags$strong(format(x$inspection_date, "%Y-%m-%d")))),
           tags$p(tags$strong("CAMIS: "), htmlEscape(x$camis),
                  tags$br(), tags$strong("Address: "), htmlEscape(address_text(x)),
                  tags$br(), tags$strong("Borough: "), htmlEscape(coalesce(x$boro, "Not available")),
                  tags$br(), tags$strong("Cuisine: "), htmlEscape(coalesce(x$cuisine_description, "Not available")),
                  tags$br(), tags$strong("Inspection type: "), htmlEscape(x$inspection_type),
                  tags$br(), tags$strong("Recorded violation codes: "), x$n_violations,
                  tags$br(), tags$strong("Critical status: "), critical_status_label(x$has_critical)))
}

explorer_boroughs <- sort(unique(na.omit(restaurant_latest$boro)))
explorer_cohort <- restaurant_latest |>
  filter(!is.na(has_critical)) |>
  select(camis, inspection_id, boro, grade, nta, valid_nta)

explorer_records <- violations_latest |>
  filter(critical_flag == "Critical", !is.na(violation_code), violation_code != "") |>
  select(camis, inspection_id, violation_code, violation_description) |>
  semi_join(explorer_cohort, by = c("camis", "inspection_id"))

explorer_descriptions <- explorer_records |>
  group_by(violation_code) |>
  summarise(description = first(violation_description[
    !is.na(violation_description) & nzchar(violation_description)
  ], default = "Description unavailable"), .groups = "drop") |>
  arrange(violation_code)

explorer_records <- explorer_records |>
  distinct(camis, inspection_id, violation_code)

explorer_percent <- function(x) {
  if_else(is.na(x), "Unavailable", scales::percent(x, accuracy = 0.1))
}

explorer_fraction <- function(affected, eligible, prevalence) {
  paste0(scales::comma(affected), " of ", scales::comma(eligible),
         " restaurants (", explorer_percent(prevalence), ")")
}

explorer_analysis <- function(why, finding, next_question) {
  tags$section(class = "ce-analysis",
    style = "margin-top: 14px; padding: 14px 16px 7px; border-left: 3px solid #2C7FB8; background: #f4f6f8;",
    tags$h4(style = "margin: 0 0 10px;", "Analysis"),
    tags$p(tags$strong("Why this view? "), why),
    tags$p(tags$strong("What we found. "), finding),
    tags$p(tags$strong("What to check next. "), next_question)
  )
}

explorer_hover <- function(code, area, affected, eligible, prevalence) {
  description <- explorer_descriptions$description[
    match(code, explorer_descriptions$violation_code)
  ]
  description <- gsub("\n", "<br>", htmlEscape(str_wrap(description, width = 55)), fixed = TRUE)
  paste0("<b>", htmlEscape(area), "</b><br>",
         "Code: ", htmlEscape(code), "<br>", description, "<br>",
         "Affected restaurants: ", scales::comma(affected), "<br>",
         "Eligible restaurants (denominator): ", scales::comma(eligible), "<br>",
         "Prevalence: ", explorer_percent(prevalence))
}

critical_explorer_panel <- function() {
  tags$div(class = "comparison-page analysis-explorer", id = "rq3-explorer",
    tags$h3(class = "analysis-explorer-title", "Critical Violation Explorer"),
    div(class = "filter-panel",
      fluidRow(
        column(4, selectInput("ce_borough", "Borough", c("All boroughs" = "", explorer_boroughs))),
        column(3, selectInput("ce_grade", "Grade", c("All grades" = "", "A", "B", "C"))),
        column(5, selectizeInput("ce_code", "Violation type",
          choices = c("All critical codes" = "", setNames(
            explorer_descriptions$violation_code,
            paste(explorer_descriptions$violation_code,
                  str_trunc(explorer_descriptions$description, 75), sep = " — ")
          )),
          options = list(allowEmptyOption = TRUE, placeholder = "All critical codes")))
      ),
      tags$small("Percentages use all matching restaurants with known critical status. Hover for exact counts and an original inspection description for the code.")
    ),
    div(class = "comparison-section",
      h4(textOutput("ce_rank_title", inline = TRUE)),
      plotly::plotlyOutput("ce_top", height = "390px"),
      uiOutput("ce_top_analysis")),
    div(class = "comparison-section",
      h4("Prevalence by borough"),
      plotly::plotlyOutput("ce_heatmap", height = "330px"),
      uiOutput("ce_heatmap_analysis")),
    div(class = "comparison-section",
      h4(textOutput("ce_map_title", inline = TRUE)),
      leafletOutput("ce_map", height = "490px"),
      tags$p(class = "app-note", "The map uses 2010 Neighborhood Tabulation Areas. Areas without eligible restaurants are gray. Compare small denominators with care."),
      uiOutput("ce_map_analysis")
    )
  )
}

bind_critical_explorer <- function(input, output) {
  eligible <- reactive({
    data <- explorer_cohort
    if (isTruthy(input$ce_borough)) data <- filter(data, boro == input$ce_borough)
    if (isTruthy(input$ce_grade)) data <- filter(data, grade == input$ce_grade)
    data
  })

  records <- reactive({
    inner_join(explorer_records, eligible(), by = c("camis", "inspection_id"))
  })

  ranking <- reactive({
    code <- input$ce_code
    if (isTruthy(code)) {
      req(code %in% explorer_descriptions$violation_code)
      affected <- n_distinct(records()$camis[records()$violation_code == code])
      result <- tibble(violation_code = code, affected = affected)
    } else {
      result <- records() |>
        summarise(affected = n_distinct(camis), .by = violation_code) |>
        arrange(desc(affected), violation_code) |>
        slice_head(n = 10)
    }
    result |>
      mutate(eligible = nrow(eligible()),
             prevalence = if_else(eligible > 0, affected / eligible, NA_real_))
  })

  borough_summary <- reactive({
    codes <- ranking()$violation_code
    boroughs <- if (isTruthy(input$ce_borough)) input$ce_borough else explorer_boroughs
    expand_grid(boro = boroughs, violation_code = codes) |>
      left_join(count(eligible(), boro, name = "eligible"), by = "boro") |>
      left_join(
        records() |> summarise(affected = n_distinct(camis), .by = c(boro, violation_code)),
        by = c("boro", "violation_code")
      ) |>
      mutate(eligible = coalesce(eligible, 0L), affected = coalesce(affected, 0L),
             prevalence = if_else(eligible > 0, affected / eligible, NA_real_))
  })

  map_code <- reactive({
    validate(need(nrow(ranking()) > 0, "No critical codes were recorded for these filters."))
    ranking()$violation_code[[1]]
  })

  neighborhood_summary <- reactive({
    code <- map_code()
    nta_boundaries |>
      left_join(eligible() |> filter(valid_nta) |> count(nta, name = "eligible"),
                by = c("ntacode" = "nta")) |>
      left_join(
        records() |> filter(valid_nta, violation_code == code) |>
          summarise(affected = n_distinct(camis), .by = nta),
        by = c("ntacode" = "nta")
      ) |>
      mutate(eligible = coalesce(eligible, 0L), affected = coalesce(affected, 0L),
             prevalence = if_else(eligible > 0, affected / eligible, NA_real_),
             hover = explorer_hover(code, paste(ntaname, boro_name, sep = " · "),
                                    affected, eligible, prevalence))
  })

  output$ce_rank_title <- renderText({
    if (isTruthy(input$ce_code)) "Selected critical violation" else "Top 10 critical violations"
  })

  output$ce_map_title <- renderText({
    paste0("NYC neighborhoods · ", map_code(),
           if (!isTruthy(input$ce_code)) " (most frequent under current filters)")
  })

  output$ce_top_analysis <- renderUI({
    data <- ranking()
    req(nrow(eligible()) > 0, nrow(data) > 0)
    first_code <- data[1, ]
    verb <- if (isTruthy(input$ce_code)) {
      "The selected code, "
    } else if (sum(data$affected == first_code$affected) > 1) {
      "Tied for the most frequently recorded code, "
    } else {
      "The most frequently recorded code, "
    }
    explorer_analysis(
      "A letter grade summarizes an inspection. Counting the restaurants with each code shows which specific findings were common in the filtered group.",
      paste0(verb, first_code$violation_code, ", appeared in ",
             explorer_fraction(first_code$affected, first_code$eligible, first_code$prevalence),
             " under the current filters."),
      "A percentage for the entire selection can hide differences between boroughs. Use the heatmap below to compare rates with each borough's own denominator."
    )
  })

  output$ce_heatmap_analysis <- renderUI({
    data <- borough_summary() |> filter(eligible > 0)
    req(nrow(data) > 0)
    n_boroughs <- n_distinct(data$boro)
    if (n_boroughs == 1) {
      finding <- paste0(
        "Only ", data$boro[[1]], " has eligible restaurants under these filters. Each code in this row uses the same denominator of ",
        scales::comma(data$eligible[[1]]), " restaurants."
      )
      next_question <- "Select all boroughs to compare across NYC, or use the map to examine variation within this borough."
    } else {
      spans <- data |>
        summarise(gap = max(prevalence) - min(prevalence), .by = violation_code) |>
        arrange(desc(gap), violation_code)
      code <- spans$violation_code[[1]]
      gap <- spans$gap[[1]]
      if (gap == 0) {
        finding <- "The displayed codes have identical observed rates across the eligible boroughs, comparing each code separately."
      } else {
        by_borough <- data |> filter(violation_code == code) |> arrange(prevalence, boro)
        low <- slice_head(by_borough, n = 1)
        high <- slice_tail(by_borough, n = 1)
        contrast <- if (nrow(spans) > 1) " has the largest observed gap among the displayed codes" else " varies across boroughs"
        finding <- paste0(
          code, contrast, ". For example, ", low$boro, " recorded ",
          explorer_fraction(low$affected, low$eligible, low$prevalence), ", while ",
          high$boro, " recorded ", explorer_fraction(high$affected, high$eligible, high$prevalence),
          ", a difference of ", sprintf("%.1f", 100 * gap), " percentage points."
        )
      }
      next_question <- paste0(
        "Borough percentages still average over many neighborhoods. ",
        if (map_code() != code) paste0("Select ", code, " under Violation type to map this comparison. ") else "",
        "Check the neighborhood map for local variation."
      )
    }
    explorer_analysis(
      "Rankings tell us how common a code was overall. The heatmap asks whether the same code was equally common across boroughs.",
      finding, next_question
    )
  })

  output$ce_map_analysis <- renderUI({
    data <- neighborhood_summary() |> st_drop_geometry()
    code <- map_code()
    comparisons <- data |> filter(eligible >= 30) |> arrange(prevalence, ntaname)
    total <- sum(data$eligible)
    affected <- sum(data$affected)
    if (total == 0) {
      finding <- "No restaurants under these filters could be matched to an NTA. Gray areas have no eligible denominator."
    } else {
      coverage <- paste0(code, " was recorded for ",
                         explorer_fraction(affected, total, affected / total),
                         " with a matched neighborhood.")
      if (nrow(comparisons) < 2) {
        finding <- paste0(coverage, " Fewer than two NTAs have 30 eligible restaurants, so a rate comparison could be unstable.")
      } else {
        low <- slice_head(comparisons, n = 1)
        high <- slice_tail(comparisons, n = 1)
        comparison <- if (low$prevalence == high$prevalence) {
          paste0(" All ", nrow(comparisons), " NTAs with at least 30 eligible restaurants had the same observed rate.")
        } else {
          paste0(" Among NTAs with at least 30 eligible restaurants, the observed range runs from ",
                 low$ntaname, " (", explorer_fraction(low$affected, low$eligible, low$prevalence),
                 ") to ", high$ntaname, " (",
                 explorer_fraction(high$affected, high$eligible, high$prevalence), ").")
        }
        finding <- paste0(coverage, comparison)
      }
    }
    explorer_analysis(
      "The map checks whether a borough-level pattern also varies by neighborhood. The 30-restaurant threshold is used only for the comparison in this note.",
      finding,
      "Try one grade at a time to see whether the geographic pattern persists within that grade. Check the denominators before comparing. Inspection timing and the mix of restaurants could also contribute to the pattern."
    )
  })

  output$ce_top <- plotly::renderPlotly({
    validate(need(nrow(eligible()) > 0, "No eligible restaurants match these filters."))
    data <- ranking()
    validate(need(nrow(data) > 0, "No critical codes were recorded for these filters."))
    data$hover <- explorer_hover(data$violation_code, "Current selection",
                                 data$affected, data$eligible, data$prevalence)
    data$display <- paste0(scales::percent(data$prevalence, accuracy = 0.1),
                           " · ", scales::comma(data$affected))
    plotly::plot_ly(data, x = ~prevalence, y = ~violation_code, type = "bar",
                    orientation = "h", marker = list(color = "#2C7FB8"),
                    hovertext = ~hover, hoverinfo = "text", text = ~display,
                    textposition = "outside", cliponaxis = FALSE) |>
      plotly::layout(xaxis = list(title = "Restaurant prevalence", tickformat = ".0%",
                                 range = c(0, min(1.22, max(.03, max(data$prevalence) * 1.18)))),
                     yaxis = list(title = "Violation code", categoryorder = "array",
                                  categoryarray = rev(data$violation_code)),
                     margin = list(l = 75, r = 65, t = 10, b = 60))
  })

  output$ce_heatmap <- plotly::renderPlotly({
    data <- borough_summary()
    validate(need(nrow(data) > 0, "No critical codes were recorded for these filters."))
    boroughs <- unique(data$boro)
    codes <- ranking()$violation_code
    as_grid <- function(x) matrix(x, nrow = length(boroughs), byrow = TRUE)
    hover <- explorer_hover(data$violation_code, data$boro, data$affected,
                            data$eligible, data$prevalence)
    # Below-scale values are displayed in gray and retain their hover details.
    colors <- list(list(0, "#D9D9D9"), list(.009, "#D9D9D9"), list(.01, "#F0F8FC"),
                   list(.12, "#ABD3E7"), list(.30, "#4596C0"), list(1, "#17324D"))
    plotly::plot_ly(x = codes, y = boroughs,
                    z = as_grid(replace_na(data$prevalence, -.01)),
                    text = as_grid(hover), hoverinfo = "text", type = "heatmap",
                    colorscale = colors, zmin = -.01, zmax = 1, xgap = 2, ygap = 2,
                    colorbar = list(title = "Prevalence", tickvals = c(0, .25, .5, .75, 1),
                                    tickformat = ".0%")) |>
      plotly::layout(xaxis = list(title = "Violation code", type = "category"),
                     yaxis = list(title = "", type = "category", autorange = "reversed"),
                     margin = list(l = 100, r = 25, t = 10, b = 55))
  })

  output$ce_map <- renderLeaflet({
    data <- neighborhood_summary()
    palette <- colorBin(c("#F0F8FC", "#ABD3E7", "#72B1D1", "#4596C0", "#21618A", "#17324D"),
                        domain = c(0, 1), bins = c(0, .05, .10, .20, .35, .60, 1),
                        na.color = "#D9D9D9")
    leaflet(data) |>
      addTiles() |>
      addPolygons(fillColor = ~palette(prevalence), fillOpacity = .8,
                  color = "#FFFFFF", weight = 1,
                  label = lapply(data$hover, HTML),
                  highlightOptions = highlightOptions(weight = 2, color = "#17324D",
                                                      bringToFront = TRUE)) |>
      addLegend(pal = palette, values = c(0, 1, NA_real_), title = "Restaurant prevalence",
                labFormat = labelFormat(transform = function(x) x * 100, suffix = "%"),
                na.label = "No eligible restaurants", position = "bottomright") |>
      fitBounds(-74.27, 40.49, -73.68, 40.93)
  })

  invisible(list(eligible = eligible, ranking = ranking, borough_summary = borough_summary,
                 neighborhood_summary = neighborhood_summary))
}

welcome_destinations <- c(
  welcome_map = "Explore Map",
  welcome_compare = "Compare Restaurants"
)

welcome_title_line <- function(words) {
  tags$span(class = "welcome-title-line", `aria-hidden` = "true",
    lapply(words, function(word) {
      tags$span(class = "welcome-word",
        lapply(strsplit(word, "", fixed = TRUE)[[1]], function(letter) {
          tags$span(class = if (grepl("^[A-Z]$", letter)) "welcome-letter" else "welcome-mark",
                    letter)
        }))
    }))
}

welcome_link <- function(id, title, description, onclick = NULL) {
  actionLink(id, class = "welcome-project-link", onclick = onclick, label = tagList(
    tags$span(class = "welcome-project-name", title),
    tags$span(class = "welcome-project-note", description),
    tags$span(class = "welcome-arrow", `aria-hidden` = "true", "↗")
  ))
}

welcome_tab <- function() {
  tabPanel("Welcome", value = "Welcome",
    tags$head(tags$link(rel = "stylesheet", type = "text/css", href = "welcome.css")),
    tags$main(class = "welcome-page",
      tags$div(class = "welcome-inner",
        tags$section(class = "welcome-hero", `aria-labelledby` = "welcome-title",
          tags$div(class = "welcome-story",
            tags$p(class = "welcome-kicker", "Food"),
            tags$h1(id = "welcome-title", class = "welcome-title",
                    `aria-label` = "What's Behind the Grade?",
                    welcome_title_line(c("WHAT’S")),
                    welcome_title_line(c("BEHIND", "THE")),
                    welcome_title_line(c("GRADE?"))),
            tags$p(class = "welcome-lede",
                   "We notice how food looks and how it tastes. Food safety is harder to see."),
            tags$p(class = "welcome-motivation",
                   "A letter grade is easy to spot in a New York restaurant window. We started this project to see how much that letter tells us. Can restaurants with the same grade have different inspection findings? Which critical violations are most common, and how do they vary across the city?")
          ),
          tags$figure(class = "welcome-photo",
            tags$img(src = "welcome-food-original.png", width = "965", height = "1250",
                     alt = "Food photo collage with soft serve, shared plates, salmon bagels, and an egg sandwich.")
          )
        ),
        tags$section(class = "welcome-explore", `aria-labelledby` = "welcome-explore",
          tags$h2(id = "welcome-explore", "Explore the Project"),
          tags$div(class = "welcome-projects",
            welcome_link("welcome_map", "Explore Map",
                         "See how recorded critical violations vary across NYC neighborhoods."),
            welcome_link("welcome_compare", "Compare Restaurants",
                         "Compare what inspectors found at two restaurants, even when their grades match."),
            welcome_link("welcome_violations", "Critical Violation Explorer",
                         "See the most common codes and where each violation was recorded.",
                         onclick = paste(
                           "$('a[data-value=\"Analysis\"]').tab('show');",
                           "window.requestAnimationFrame(function() {",
                           "document.getElementById('rq3-explorer').scrollIntoView({block: 'start'});",
                           "}); return false;"
                         ))
          )
        ),
        tags$section(class = "welcome-team", `aria-labelledby` = "welcome-team",
          tags$h2(id = "welcome-team", "The Team"),
          tags$ul(
            lapply(c("Xinying Zou", "Chen Li", "Rachel Liu", "Fan Bu", "Yihui Luo"), tags$li)
          )
        )
      )
    )
  )
}

report_document <- function(file, id, title) {
  tagList(
    tags$p(class = "app-note", style = "margin-top: 0; text-align: right;",
      tags$a(href = file, target = "_blank", rel = "noopener", "Open in a new tab")
    ),
    tags$iframe(
      id = id, name = id, title = title, src = file, loading = "lazy",
      style = "display: block; width: 100%; height: 75vh; border: 1px solid #dce3ea; border-radius: 8px; background: #fff;",
      onload = paste(
        "(function(frame) {",
        "var content = frame.contentDocument.querySelector('.main-container');",
        "if (!content || !window.ResizeObserver) return;",
        "if (frame.analysisResize) frame.analysisResize.disconnect();",
        "function resize() { if (content.offsetHeight) frame.style.height = (content.offsetHeight + 40) + 'px'; }",
        "frame.analysisResize = new ResizeObserver(resize);",
        "frame.analysisResize.observe(content); resize();",
        "})(this);"
      )
    )
  )
}

analysis_section_ids <- c(
  "Analysis population" = "analysis-population-and-outcomes",
  "RQ1 · Geographic patterns" = "rq1.-how-does-recorded-critical-violation-prevalence-vary-across-nyc",
  "RQ2 · Within-grade differences" = "rq2.-how-much-do-recorded-findings-vary-within-the-same-grade",
  "RQ3 · Critical violation types" = "rq3.-which-critical-violation-types-were-most-common",
  "Interactive tools" = "interactive-tools",
  "Discussion" = "discussion",
  "Limitations" = "limitations"
)
analysis_rq3_id <- unname(analysis_section_ids[[4]])

analysis_sidebar <- function() {
  tags$nav(class = "filter-panel analysis-sidebar", `aria-label` = "Analysis sections",
    tags$h2("On this page"),
    tags$ul(class = "nav nav-pills nav-stacked",
      lapply(names(analysis_section_ids), function(label) {
        tags$li(tags$a(href = paste0("#", analysis_section_ids[[label]]), label))
      })
    )
  )
}

analysis_tab <- function() {
  # Reuse the knit report markup and images without its standalone page chrome.
  report <- xml2::read_html(file.path(project_root, "shiny_app", "www", "additional-analysis.html"))
  sections <- lapply(unname(analysis_section_ids), function(id) {
    node <- xml2::xml_find_first(report, sprintf("//div[@id='%s']", id))
    stopifnot(!inherits(node, "xml_missing"))
    is_rq3 <- identical(id, analysis_rq3_id)
    if (is_rq3) {
      xml2::xml_remove(xml2::xml_find_all(node, "./div[@class='figure']"))
    }
    tags$section(id = id,
      HTML(paste(as.character(xml2::xml_children(node)), collapse = "\n")),
      if (is_rq3) critical_explorer_panel()
    )
  })
  tabPanel("Analysis",
    tags$head(tags$link(rel = "stylesheet", href = "analysis.css")),
    tags$main(class = "app-shell analysis-layout",
      analysis_sidebar(),
      tags$article(class = "analysis-chapter",
        tags$h1("Additional Analysis & Discussion"),
        sections
      )
    )
  )
}

ui <- navbarPage(
  title = "What's Behind the Grade?", id = "main_nav", inverse = TRUE,
  header = tags$head(tags$style(HTML("body { background: #f4f6f8; color: #243447; } .navbar { background: #17324d; border: 0; border-radius: 0; margin-bottom: 0; } .navbar-brand, .navbar-nav > li > a { color: #ffffff !important; } .navbar-nav > .active > a, .navbar-nav > .active > a:hover { background: #2c7fb8 !important; } .app-shell { padding: 22px 26px 28px; } .summary-card { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 14px 16px; min-height: 86px; margin-bottom: 18px; box-shadow: 0 1px 2px rgba(23,50,77,.05); } .summary-value { font-size: 23px; font-weight: 600; color: #17324d; line-height: 1.2; } .summary-label { color: #5b6770; font-size: 12px; text-transform: uppercase; letter-spacing: .04em; margin-bottom: 7px; } .filter-panel { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 16px; box-shadow: 0 1px 2px rgba(23,50,77,.05); } .filter-panel .form-group { margin-bottom: 14px; } .filter-panel .checkbox { margin-top: 8px; margin-bottom: 8px; } .map-panel { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 8px; box-shadow: 0 1px 2px rgba(23,50,77,.05); } .map-panel .leaflet-container { border-radius: 6px; } .app-note { color: #5b6770; font-size: 12px; margin-top: 14px; } .details-panel { margin-top: 16px; } .restaurant-cluster { background: #5b6770; border: 2px solid #17324d; border-radius: 50%; color: white; text-align: center; font-weight: 700; line-height: 32px; width: 36px !important; height: 36px !important; } .comparison-page { font-family: -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif; color: #243447; } .comparison-page h2 { color: #17324d; font-size: 31px; font-weight: 700; line-height: 1.2; margin: 0 0 8px; } .comparison-intro { color: #4f5d66; font-size: 15px; line-height: 1.55; margin: 0 0 24px; } .comparison-page h3 { color: #17324d; font-size: 23px; font-weight: 600; line-height: 1.3; margin: 0 0 14px; padding-bottom: 10px; border-bottom: 1px solid #e2e7eb; } .comparison-page h4 { font-weight: 600; } .comparison-toolbar { display: flex; gap: 12px; align-items: end; margin-bottom: 12px; } .comparison-toolbar .form-group { margin-bottom: 0; } .comparison-toolbar .example-control { flex: 0 0 190px; } .comparison-toolbar .toolbar-button { flex: 0 0 150px; } .comparison-card { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 18px; min-height: 255px; margin-bottom: 16px; box-shadow: 0 1px 2px rgba(23,50,77,.05); } .comparison-card h3 { color: #5b6770; font-size: 12px; letter-spacing: .05em; text-transform: uppercase; margin-top: 0; border-bottom: 0; padding-bottom: 0; } .comparison-card h4 { overflow-wrap: anywhere; font-size: 23px; color: #17324d; margin: 5px 0 12px; } .comparison-highlight { display: grid; grid-template-columns: repeat(4, 1fr); gap: 10px; margin: 14px 0; } .comparison-highlight > div { background: #f0f4f8; border-radius: 6px; padding: 9px; } .comparison-label { display: block; color: #5b6770; font-size: 12px; font-weight: 500; text-transform: uppercase; margin-bottom: 4px; } .grade-value, .metric-value { font-size: 28px; font-weight: 700; } .grade-A { color: #2C7FB8; } .grade-B { color: #7FCDBB; } .grade-C { color: #D95F02; } .comparison-card > p, .comparison-section p { color: #39464f; font-size: 15px; font-weight: 400; line-height: 1.55; } .comparison-card > p strong { font-weight: 600; } .comparison-section { background: #ffffff; border: 1px solid #dce3ea; border-radius: 8px; padding: 20px; margin-top: 20px; } .comparison-section h4.comparison-headline { color: #17324d; font-size: 19px; font-weight: 600; line-height: 1.4; margin: 6px 0 10px; } .comparison-section h3 + .comparison-headline:before { content: \"KEY FINDING\"; display: block; color: #2C7FB8; font-size: 12px; font-weight: 600; letter-spacing: .08em; margin-bottom: 6px; } .comparison-section .app-note { color: #6b747b; font-size: 13px; line-height: 1.45; margin-top: 14px; } .comparison-stat-row { display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px; margin: 0 0 18px; } .comparison-stat { background: #f0f4f8; border-radius: 6px; padding: 12px 14px; color: #5b6770; font-size: 13px; line-height: 1.4; } .comparison-stat strong { display: block; color: #17324d; font-size: 28px; font-weight: 700; margin-top: 4px; } .comparison-table { width: 100%; overflow-wrap: anywhere; } .comparison-table th, .comparison-table td { white-space: normal !important; vertical-align: top; } .comparison-section table { width: 100%; font-size: 14px; line-height: 1.55; } .comparison-section table th { font-weight: 600; color: #39464f; border-bottom: 1px solid #dce3ea; padding: 9px 8px; } .comparison-section table td { font-weight: 400; color: #39464f; border-top: 1px solid #edf0f2; padding: 9px 8px; } .comparison-section table td:nth-child(3), .comparison-section table td:nth-child(4) { color: #5b6770; } @media (max-width: 900px) { .app-shell { padding: 16px; } .summary-card { min-height: 78px; } .comparison-toolbar { display: block; } .comparison-toolbar > * { margin-bottom: 10px; } .comparison-toolbar .example-control, .comparison-toolbar .toolbar-button { width: 100%; } .comparison-highlight { grid-template-columns: repeat(2, 1fr); } .comparison-stat-row { grid-template-columns: 1fr; } .comparison-section { padding: 16px; } .comparison-section table { font-size: 13px; } }"))),
  welcome_tab(),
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
  tabPanel("Compare Restaurants", div(class = "app-shell comparison-page",
    h2("Compare Restaurants"),
    p(class = "comparison-intro", "Explore how two selected inspections can have different findings, even when their letter grade or score is the same."),
    fluidRow(
      column(6, selectizeInput("restaurant1", "Restaurant 1", choices = NULL, options = list(placeholder = "Search name, CAMIS, address, or borough...", valueField = "value", labelField = "label", searchField = "label", maxOptions = 100))),
      column(6, selectizeInput("restaurant2", "Restaurant 2", choices = NULL, options = list(placeholder = "Search name, CAMIS, address, or borough...", valueField = "value", labelField = "label", searchField = "label", maxOptions = 100)))
    ),
    div(class = "comparison-toolbar",
      div(class = "example-control", selectInput("example_pair", "Example comparisons", choices = c("Select an example" = "", "Grade A, score 5" = "pair5", "Grade A, score 6" = "pair6", "Grade A, score 7" = "pair7"), selected = "")),
      div(class = "toolbar-button", actionButton("swap_restaurants", "Swap Restaurants", class = "btn-primary", width = "100%")),
      div(class = "toolbar-button", actionButton("reset_comparison", "Reset Comparison", width = "100%"))
    ),
    uiOutput("comparison_empty"),
    fluidRow(column(6, uiOutput("restaurant1_card")), column(6, uiOutput("restaurant2_card"))),
    uiOutput("comparison_summary"),
    uiOutput("violation_comparison"),
    tags$p(class = "app-note", "Data snapshot: December 5, 2026. Each restaurant is represented by its latest eligible graded inspection. The selected inspection may not be the restaurant's most recent inspection of any type. Example comparisons are deliberately selected illustrative examples, not random pairs or current restaurant safety assessments. Different inspection dates limit direct comparability. Recorded critical violations do not establish current restaurant safety and are not a food-poisoning probability.")
  )),
  analysis_tab(),
  tabPanel("Final Report",
    tags$main(class = "app-shell", style = "max-width: 1120px; margin: 0 auto;",
      report_document("final-report.html", "final-report-document", "Team Final Report")
    )
  )
)

server <- function(input, output, session) {
  bind_critical_explorer(input, output)

  for (id in names(welcome_destinations)) {
    local({
      link_id <- id
      destination <- welcome_destinations[[link_id]]
      observeEvent(input[[link_id]], updateNavbarPage(session, "main_nav", selected = destination))
    })
  }

  updateSelectizeInput(session, "restaurant1", choices = comparison_choices,
                       selected = character(0), server = TRUE)
  updateSelectizeInput(session, "restaurant2", choices = comparison_choices,
                       selected = character(0), server = TRUE)

  comparison_selection <- reactive({
    first <- restaurant_latest |> filter(camis == input$restaurant1)
    second <- restaurant_latest |> filter(camis == input$restaurant2)
    list(first = first, second = second)
  })

  comparison_pair <- reactive({
    selected <- comparison_selection()
    if (!nrow(selected$first) || !nrow(selected$second) ||
        selected$first$camis == selected$second$camis) return(NULL)
    selected
  })

  output$comparison_empty <- renderUI({
    selected <- comparison_selection()
    if (!nrow(selected$first) && !nrow(selected$second)) {
      return(tags$div(class = "comparison-section", p("Select two restaurants or choose an example comparison to get started.")))
    }
    if (!nrow(selected$first) || !nrow(selected$second)) {
      return(tags$div(class = "comparison-section", p("Select a second restaurant to complete the comparison.")))
    }
    if (selected$first$camis == selected$second$camis) {
      return(tags$div(class = "comparison-section", p("Please select two different restaurants.")))
    }
    NULL
  })

  output$restaurant1_card <- renderUI({
    pair <- comparison_pair()
    if (is.null(pair)) return(NULL)
    comparison_card(pair$first, 1)
  })

  output$restaurant2_card <- renderUI({
    pair <- comparison_pair()
    if (is.null(pair)) return(NULL)
    comparison_card(pair$second, 2)
  })

  output$comparison_summary <- renderUI({
    pair <- comparison_pair()
    if (is.null(pair)) return(NULL)
    first_restaurant <- pair$first
    second_restaurant <- pair$second
    same_grade <- identical(as.character(first_restaurant$grade), as.character(second_restaurant$grade))
    same_score <- identical(first_restaurant$score, second_restaurant$score)
    different_critical <- !is.na(first_restaurant$n_critical) && !is.na(second_restaurant$n_critical) && first_restaurant$n_critical != second_restaurant$n_critical
    headline <- if (same_grade && same_score && different_critical) {
      "Same grade. Same score. Different inspection findings."
    } else if (same_grade && same_score) {
      "Same grade. Same score. Compare the recorded inspection details."
    } else if (same_grade) {
      "Same grade. Different inspection scores and findings."
    } else {
      "Different grades. Compare the recorded inspection details."
    }
    detail <- if (same_grade && same_score && first_restaurant$n_violations == second_restaurant$n_violations && different_critical) {
      paste0("Both inspections recorded ", first_restaurant$n_violations, " violation codes, but the number of recorded critical codes differed.")
    } else NULL
    tags$div(class = "comparison-section", h3("Comparison summary"), h4(class = "comparison-headline", headline),
             if (!is.null(detail)) p(detail),
             p(class = "app-note", "These are selected inspection records, not a current restaurant safety assessment."))
  })

  comparison_tables <- reactive({
    pair <- comparison_pair()
    if (is.null(pair)) return(NULL)
    first_restaurant <- pair$first
    second_restaurant <- pair$second
    first_v <- comparison_violations(pair$first$inspection_id)
    second_v <- comparison_violations(pair$second$inspection_id)
    all_codes <- sort(union(first_v$violation_code, second_v$violation_code))
    first_matrix <- first_v |>
      mutate(severity = violation_severity(critical_flag), type = violation_type(short_label, violation_description)) |>
      group_by(violation_code) |>
      summarise(restaurant1_status = paste(unique(severity), collapse = "; "),
                violation_type_1 = paste(unique(type), collapse = "; "), .groups = "drop")
    second_matrix <- second_v |>
      mutate(severity = violation_severity(critical_flag), type = violation_type(short_label, violation_description)) |>
      group_by(violation_code) |>
      summarise(restaurant2_status = paste(unique(severity), collapse = "; "),
                violation_type_2 = paste(unique(type), collapse = "; "), .groups = "drop")
    code_table <- tibble(violation_code = all_codes) |>
      left_join(first_matrix,
                by = "violation_code") |>
      left_join(second_matrix,
                by = "violation_code") |>
      mutate(violation_type = coalesce(violation_type_1, violation_type_2, "Unknown / Unavailable"),
             restaurant1_status = coalesce(restaurant1_status, "Not recorded"),
             restaurant2_status = coalesce(restaurant2_status, "Not recorded")) |>
      select(violation_code, violation_type, restaurant1_status, restaurant2_status)
    all_records <- bind_rows(
      first_v |> mutate(restaurant = "Restaurant 1"),
      second_v |> mutate(restaurant = "Restaurant 2")) |>
      mutate(short_label = coalesce(short_label, "Label unavailable")) |>
      select(restaurant, violation_code, critical_flag, short_label, violation_description)
    list(code_table = code_table, all_records = all_records,
         n_first_only = sum(all_codes %in% first_v$violation_code & !(all_codes %in% second_v$violation_code)),
         n_shared = sum(all_codes %in% first_v$violation_code & all_codes %in% second_v$violation_code),
         n_second_only = sum(!(all_codes %in% first_v$violation_code) & all_codes %in% second_v$violation_code),
         first_name = first_restaurant$dba, second_name = second_restaurant$dba)
  })

  output$violation_comparison <- renderUI({
    tables <- comparison_tables()
    if (is.null(tables)) return(NULL)
    tags$div(class = "comparison-section", h3("Shared and unique violation codes"),
             div(class = "comparison-stat-row",
                 div(class = "comparison-stat", tags$span("Codes recorded only for Restaurant 1"), tags$strong(tables$n_first_only)),
                 div(class = "comparison-stat", tags$span("Shared violation codes"), tags$strong(tables$n_shared)),
                 div(class = "comparison-stat", tags$span("Codes recorded only for Restaurant 2"), tags$strong(tables$n_second_only))),
             tableOutput("comparison_codes"), h3("Complete recorded violation descriptions"),
             tableOutput("all_violations"))
  })

  output$comparison_codes <- renderTable({
    tables <- comparison_tables()
    if (is.null(tables)) return(NULL)
    out <- tables$code_table
    names(out) <- c("Violation Code", "Violation Type", tables$first_name, tables$second_name)
    out
  }, striped = TRUE, bordered = FALSE, hover = TRUE, na = "Not recorded")

  output$all_violations <- renderTable({
    tables <- comparison_tables()
    if (is.null(tables)) return(NULL)
    out <- tables$all_records
    out$restaurant <- ifelse(out$restaurant == "Restaurant 1", tables$first_name, tables$second_name)
    names(out) <- c("Restaurant", "Violation Code", "Severity", "Violation Type", "Original Description")
    out
  }, striped = TRUE, bordered = FALSE, hover = TRUE, na = "Not available")

  observeEvent(input$swap_restaurants, {
    current1 <- input$restaurant1
    current2 <- input$restaurant2
    updateSelectizeInput(session, "restaurant1", choices = comparison_choices,
                         selected = current2, server = TRUE)
    updateSelectizeInput(session, "restaurant2", choices = comparison_choices,
                         selected = current1, server = TRUE)
  })

  observeEvent(input$reset_comparison, {
    updateSelectizeInput(session, "restaurant1", selected = character(0))
    updateSelectizeInput(session, "restaurant2", selected = character(0))
    updateSelectInput(session, "example_pair", selected = "")
  })

  comparison_examples <- list(
    pair5 = c("41470237", "50122743"),
    pair6 = c("50149513", "50009079"),
    pair7 = c("40483597", "40391284"))

  observeEvent(input$example_pair, {
    if (!is.null(input$example_pair) && input$example_pair %in% names(comparison_examples)) {
      updateSelectizeInput(session, "restaurant1", choices = comparison_choices,
                           selected = comparison_examples[[input$example_pair]][1], server = TRUE)
      updateSelectizeInput(session, "restaurant2", choices = comparison_choices,
                           selected = comparison_examples[[input$example_pair]][2], server = TRUE)
    }
  })

  observeEvent(list(input$restaurant1, input$restaurant2), {
    current <- sort(c(input$restaurant1, input$restaurant2))
    matches_example <- any(vapply(comparison_examples, function(x) identical(sort(x), current), logical(1)))
    if (!matches_example && !is.null(input$example_pair) && nzchar(input$example_pair)) {
      updateSelectInput(session, "example_pair", selected = "")
    }
  }, ignoreInit = TRUE)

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
