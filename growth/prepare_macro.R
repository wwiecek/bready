# Prepare source-specific annual macroeconomic series and growth outcomes.
library(tidyverse)
library(readxl)
source("growth/common.R")

# WDI -----
wb_economies <- jsonlite::fromJSON("data/raw/wdi/economies.json")[[2]]
wb_economies <- tibble(source_code = wb_economies$id,
                       api_code = wb_economies$iso2Code,
                       economy = wb_economies$name,
                       region = wb_economies$region$value) |>
  mutate(economy_id = if_else(region == "Aggregates", NA_character_,
                              economy_id(source_code)))
check_key(wb_economies, source_code)

wdi_files <- list.files("data/raw/wdi", "-data[.]json$", full.names = TRUE)
stopifnot(length(wdi_files) == 15L)
wdi <- map_dfr(wdi_files, function(file) {
  response <- jsonlite::fromJSON(file)
  header <- response[[1]]
  rows <- response[[2]]
  code <- str_remove(basename(file), "-data[.]json$")
  stopifnot(header$pages == 1, header$total == nrow(rows),
            all(rows$indicator$id == code),
            all(rows$country$id %in% wb_economies$api_code))
  tibble(api_code = rows$country$id, year = as.integer(rows$date),
         variable = code, value = rows$value, status = na_if(rows$obs_status, ""))
}) |>
  left_join(wb_economies, by = "api_code", relationship = "many-to-one")
check_key(wdi, source_code, year, variable)
stopifnot(all(is.finite(na.omit(wdi$value))), min(wdi$year) == 1990L)
save_table(wdi, "macro/wdi")
wdi_dictionary <- map_dfr(wdi_files, function(file) {
  code <- str_remove(basename(file), "-data[.]json$")
  response <- jsonlite::fromJSON(str_replace(file, "-data", "-meta"))[[2]]
  stopifnot(nrow(response) == 1L, response$id == code, response$source$id == "2")
  tibble(variable = code, original_name = response$name,
         definition = response$sourceNote, provider = response$sourceOrganization,
         units = case_when(
           code %in% c("SP.POP.TOTL", "SP.POP.1564.TO", "SL.TLF.TOTL.IN") ~ "people",
           code == "IC.BUS.NDNS.ZS" ~ "new registrations per 1,000 people ages 15–64",
           TRUE ~ str_match(response$name, "[(]([^()]+)[)]")[, 2]
         ))
})
save_table(wdi_dictionary, "dictionary/wdi")

# Penn World Table -----
pwt <- read_excel("data/raw/pwt/pwt110.xlsx", "Data") |>
  mutate(year = as.integer(year), economy_id = economy_id(countrycode))
check_key(pwt, countrycode, year)
stopifnot(n_distinct(pwt$countrycode) == 185L,
          all(range(pwt$year) == c(1950L, 2023L)))
save_table(pwt, "macro/pwt")
pwt_dictionary <- read_excel("data/raw/pwt/pwt110.xlsx", "Legend") |>
  rename(variable = 1, definition = 2) |>
  filter(variable %in% names(pwt))
save_table(pwt_dictionary, "dictionary/pwt")

# ILOSTAT -----
ilo_area <- read_csv("data/raw/ilo/ref_area-en.csv", show_col_types = FALSE)
ilo_sources <- read_csv("data/raw/ilo/source-en.csv", show_col_types = FALSE)
ilo_status <- read_csv("data/raw/ilo/obs_status-en.csv", show_col_types = FALSE)
ilo <- map_dfr(list.files("data/raw/ilo", "[.]csv[.]gz$", full.names = TRUE),
               function(path) read_csv(path, show_col_types = FALSE)) |>
  filter(sex == "SEX_T", classif1 == "AGE_YTHADULT_YGE15", time >= 1990L) |>
  left_join(ilo_area, by = "ref_area", relationship = "many-to-one") |>
  left_join(ilo_sources, by = c("ref_area", "source"), relationship = "many-to-one") |>
  left_join(ilo_status, by = "obs_status", relationship = "many-to-one") |>
  mutate(economy_id = economy_id(ref_area), year = as.integer(time),
         employment_persons = obs_value * 1000,
         modelled_release = indicator == "EMP_2EMP_SEX_AGE_NB")
check_key(ilo, ref_area, source, indicator, year)
save_table(ilo, "macro/ilostat")
ilo_dictionary <- read_csv("data/raw/ilo/indicator-en.csv", show_col_types = FALSE) |>
  filter(indicator %in% unique(ilo$indicator))
save_table(ilo_dictionary, "dictionary/ilostat")

# Outcomes -----
wdi_levels <- wdi |>
  filter(!is.na(economy_id)) |>
  select(economy_id, year, variable, value) |>
  pivot_wider(names_from = variable, values_from = value) |>
  transmute(economy_id, year, series = "WDI",
            gdp_lcu = NY.GDP.MKTP.KN, gdp_ppp = NY.GDP.MKTP.PP.KD,
            gdp_per_capita = NY.GDP.PCAP.PP.KD,
            gdp_per_working_age = NY.GDP.MKTP.PP.KD / na_if(SP.POP.1564.TO, 0),
            gdp_per_worker = SL.GDP.PCAP.EM.KD)
pwt_levels <- pwt |>
  filter(year >= 1990L, !is.na(economy_id)) |>
  transmute(economy_id, year, series = "PWT 11.0",
            gdp = rgdpna, gdp_per_capita = rgdpna / na_if(pop, 0),
            gdp_per_worker = rgdpna / na_if(emp, 0),
            gdp_per_hour = rgdpna / na_if(emp * avh, 0),
            tfp = rtfpna, welfare_tfp = rwtfpna,
            employment = emp * 1e6, capital_per_worker = rnna / na_if(emp, 0))
ilo_levels <- ilo |>
  filter(!is.na(economy_id), !modelled_release,
         !str_detect(coalesce(source.label, ""), regex("modelled", ignore_case = TRUE)),
         !coalesce(obs_status %in% c("M", "U", "I"), FALSE)) |>
  arrange(year) |>
  mutate(spell = cumsum(obs_status %in% "B"), .by = c(economy_id, source)) |>
  transmute(economy_id, year, series = "ILOSTAT nationally reported",
            source_detail = source, spell, employment = employment_persons)

levels <- bind_rows(wdi_levels, pwt_levels, ilo_levels) |>
  mutate(source_detail = coalesce(source_detail, ""), spell = coalesce(spell, 0L)) |>
  pivot_longer(-c(economy_id, year, series, source_detail, spell),
               names_to = "outcome", values_drop_na = TRUE) |>
  filter(is.finite(value))
check_key(levels, economy_id, year, series, source_detail, spell, outcome)
save_table(levels, "macro/levels")

# Exact calendar-year endpoints. ILO growth stays within the same underlying
# survey/source and on the same side of any flagged break.
outcomes <- map_dfr(c(1L, 3L, 5L, 10L), function(horizon) {
  from <- filter(levels, value > 0)
  to <- from |> mutate(year = year - horizon) |> rename(end_value = value)
  forward <- inner_join(from, to,
             by = c("economy_id", "year", "series", "source_detail", "spell",
                    "outcome"), relationship = "one-to-one") |>
    mutate(growth = 100 / horizon * (log(end_value) - log(value)),
           horizon = horizon, start_year = year, end_year = year + horizon) |>
    select(-value, -end_value) |>
    mutate(direction = "forward")
  bind_rows(forward, mutate(forward, direction = "backward", year = end_year))
})
save_table(outcomes, "macro/growth")
outcome_dictionary <- tribble(
  ~series, ~outcome, ~units, ~definition,
  "WDI", "gdp_lcu", "constant LCU", "NY.GDP.MKTP.KN",
  "WDI", "gdp_ppp", "constant 2021 international dollars", "NY.GDP.MKTP.PP.KD",
  "WDI", "gdp_per_capita", "constant 2021 international dollars per person",
  "NY.GDP.PCAP.PP.KD",
  "WDI", "gdp_per_working_age", "constant 2021 international dollars per person aged 15–64",
  "NY.GDP.MKTP.PP.KD / SP.POP.1564.TO",
  "WDI", "gdp_per_worker", "constant 2021 international dollars per person employed",
  "SL.GDP.PCAP.EM.KD",
  "PWT 11.0", "gdp", "million 2021 US dollars", "rgdpna",
  "PWT 11.0", "gdp_per_capita", "2021 US dollars per person", "rgdpna / pop",
  "PWT 11.0", "gdp_per_worker", "2021 US dollars per person employed", "rgdpna / emp",
  "PWT 11.0", "gdp_per_hour", "2021 US dollars per hour worked", "rgdpna / (emp × avh)",
  "PWT 11.0", "tfp", "index (2021 = 1)", "rtfpna",
  "PWT 11.0", "welfare_tfp", "index (2021 = 1)", "rwtfpna",
  "PWT 11.0", "employment", "people", "emp × 1,000,000",
  "PWT 11.0", "capital_per_worker", "2021 US dollars per person employed", "rnna / emp",
  "ILOSTAT nationally reported", "employment", "people", "obs_value × 1,000"
)
save_table(outcome_dictionary, "dictionary/outcomes")
