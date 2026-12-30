# Count source coverage, usable growth endpoints and differences on overlap.
library(tidyverse)
source("growth/common.R")

db <- readRDS("data/processed/doing-business/corrected.rds")
db_dict <- readRDS("data/processed/dictionary/doing-business-corrected.rds")
br <- readRDS("data/processed/bready/scores.rds")
br_dict <- readRDS("data/processed/dictionary/bready-scores.rds")
wdi <- readRDS("data/processed/macro/wdi.rds")
pwt <- readRDS("data/processed/macro/pwt.rds")
ilo <- readRDS("data/processed/macro/ilostat.rds")
levels <- readRDS("data/processed/macro/levels.rds")
growth <- readRDS("data/processed/macro/growth.rds")

# Availability by edition -----
db_business <- db |>
  filter(geography == "economy", is.finite(value)) |>
  left_join(select(db_dict, variable, original_name, methodology), by = "variable") |>
  mutate(project = "Doing Business", worksheet = "DB21 Data")
br_business <- br |>
  filter(is.finite(value)) |>
  left_join(select(br_dict, edition, worksheet, variable, original_name),
            by = c("edition", "worksheet", "variable")) |>
  mutate(project = "B-READY")

db_topics <- db_business |>
  filter(level == "topic_score") |>
  summarise(economies = n_distinct(source_code), .by = c(edition, topic)) |>
  complete(edition = 2004:2020, topic, fill = list(economies = 0L))
save_table(db_topics, "coverage/db-topics")

br_headline <- br_business |>
  filter(str_ends(level, "_score")) |>
  summarise(economies = n_distinct(source_code),
            .by = c(edition, level, topic, pillar, original_name))
save_table(br_headline, "coverage/br-scores")

wdi_years <- wdi |>
  filter(is.finite(value), !is.na(economy_id)) |>
  summarise(economies = n_distinct(economy_id), .by = c(year, variable)) |>
  complete(year = 1990:max(wdi$year), variable, fill = list(economies = 0L))
save_table(wdi_years, "coverage/wdi-year")
macro_years <- levels |>
  summarise(economies = n_distinct(economy_id), .by = c(series, outcome, year)) |>
  complete(nesting(series, outcome), year = 1990:max(wdi$year),
           fill = list(economies = 0L))
save_table(macro_years, "coverage/macro-year")

# Cross-source coverage -----
# Assign distinct methodology segments to the two score columns that are
# unsplit in the workbook but changed during the programme.
db_business <- db_business |>
  mutate(methodology = case_when(
    level == "topic_score" & topic == "Starting a business" ~
      if_else(edition < 2017L, "DB04–16 block", "DB17–20 block"),
    level == "topic_score" & topic == "Resolving insolvency" ~
      if_else(edition < 2015L, "DB04–14 block", "DB15–20 block"),
    TRUE ~ methodology
  ))
business <- bind_rows(db_business, br_business)
business_keys <- business |>
  mutate(methodology = coalesce(methodology, ""),
         release = if_else(project == "B-READY", edition, NA_integer_)) |>
  select(project, release, edition, worksheet, variable, original_name, level,
         methodology, economy_id, reference_year)
metrics <- business_keys |>
  distinct(project, release, worksheet, variable, original_name, level, methodology)
# Multiple national data sources can supply the same employment outcome in a
# country-year. Count that country-year once in the availability audit.
forward <- growth |>
  filter(direction == "forward") |>
  distinct(economy_id, year, series, outcome, horizon)
matched <- business_keys |>
  filter(!is.na(economy_id)) |>
  inner_join(forward, by = c("economy_id", "reference_year" = "year"),
             relationship = "many-to-many") |>
  summarise(economies = n_distinct(economy_id),
            economy_years = n_distinct(economy_id, reference_year),
            .by = c(names(metrics), series, outcome, horizon))
matched <- cross_join(metrics, distinct(forward, series, outcome, horizon)) |>
  left_join(matched, by = c(names(metrics), "series", "outcome", "horizon"),
            relationship = "one-to-one") |>
  mutate(across(c(economies, economy_years), ~ replace_na(.x, 0L)))
save_table(matched, "coverage/forward-matches")

comparable <- business_keys |>
  filter(str_ends(level, "_score"), !is.na(economy_id)) |>
  arrange(edition) |>
  mutate(run = cumsum(edition - lag(edition, default = first(edition)) > 1L),
         .by = c(names(metrics), economy_id)) |>
  summarise(run_years = n_distinct(edition),
            .by = c(names(metrics), economy_id, run)) |>
  summarise(consecutive_years = max(run_years), .by = c(names(metrics), economy_id)) |>
  summarise(at_least_5 = sum(consecutive_years >= 5L),
            at_least_10 = sum(consecutive_years >= 10L),
            at_least_15 = sum(consecutive_years >= 15L),
            max_consecutive = max(consecutive_years), .by = all_of(names(metrics)))
save_table(comparable, "coverage/consecutive-scores")

# Economy identifiers and exclusions -----
ids <- bind_rows(
  distinct(db, source_code, economy, economy_id, geography) |>
    mutate(dataset = "Doing Business"),
  distinct(br, source_code, economy, economy_id) |> mutate(dataset = "B-READY"),
  distinct(wdi, source_code, economy, economy_id, region) |>
    mutate(dataset = "WDI", geography = if_else(region == "Aggregates",
                                                "aggregate", "economy")),
  distinct(pwt, source_code = countrycode, economy = country, economy_id) |>
    mutate(dataset = "PWT"),
  distinct(ilo, source_code = ref_area, economy = ref_area.label, economy_id) |>
    mutate(dataset = "ILOSTAT",
           geography = if_else(str_starts(source_code, "X"), "aggregate", "economy"))
) |>
  mutate(geography = if_else(!is.na(economy_id), "economy",
                             coalesce(geography, "economy")),
         mapping = case_when(
           geography %in% c("city", "aggregate") ~ geography,
           is.na(economy_id) ~ "unmatched",
           economy_id == "XKX" ~ "Kosovo convention",
           source_code != economy_id ~ "source code alias",
           TRUE ~ "ISO3"
         ))
save_table(ids, "coverage/economy-crosswalk")

# Source agreement on retrospective one-year growth -----
one_year <- growth |>
  filter(direction == "backward", horizon == 1L, series %in% c("WDI", "PWT 11.0")) |>
  select(economy_id, year, series, outcome, growth)
pairs <- tribble(
  ~label, ~wdi_outcome, ~pwt_outcome,
  "GDP (LCU vs national prices)", "gdp_lcu", "gdp",
  "GDP (PPP vs national prices)", "gdp_ppp", "gdp",
  "GDP per capita", "gdp_per_capita", "gdp_per_capita",
  "GDP per worker", "gdp_per_worker", "gdp_per_worker"
)
differences <- pmap_dfr(pairs, function(label, wdi_outcome, pwt_outcome) {
  from_wdi <- one_year |>
    filter(series == "WDI", outcome == wdi_outcome) |>
    select(economy_id, year, wdi_growth = growth)
  from_pwt <- one_year |>
    filter(series == "PWT 11.0", outcome == pwt_outcome) |>
    select(economy_id, year, pwt_growth = growth)
  inner_join(from_wdi, from_pwt, by = c("economy_id", "year"),
             relationship = "one-to-one") |>
    mutate(comparison = label, difference_pp = wdi_growth - pwt_growth,
           flagged = abs(difference_pp) >= 2)
})
save_table(differences, "coverage/growth-overlap")
