# Prepare the expert returns, supplemental inputs and scored WBES measures.
library(tidyverse)
library(haven)
library(readxl)
source("R/scoring_rules.R")

raw_dir <- "inputs/package/FR_WLD_2025_523/Reproducibility package/01_Raw"
read_expert <- function(file) {
  data <- read_excel(file, col_types = "text")
  labelled <- str_remove(names(data)[startsWith(names(data), "lab_")], "^lab_")
  data |>
    select(-starts_with("lab_")) |>
    mutate(across(-starts_with("v_", ignore.case = FALSE), function(x) {
      numeric <- suppressWarnings(as.numeric(x))
      tagged <- str_detect(x, "^\\.[a-z]$") %in% TRUE
      numeric[tagged] <- tagged_na(str_sub(x[tagged], 2))
      if (cur_column() %in% labelled ||
          all(is.na(x) | x == "." | tagged | !is.na(numeric))) {
        return(numeric)
      }
      x
    }))
}
expert <- read_expert(file.path(raw_dir, "01_Aggregated/BReady_Aggregate.xlsx"))
credit <- read_expert(file.path(raw_dir, "01_Aggregated/fs_ci_prep.xlsx"))
country_codes <- read_dta(file.path(raw_dir, "03_Topic_Data/Country_ISOCODE.dta"))
global <- read_dta(file.path(raw_dir, "03_Topic_Data/Global_variables.dta"))
gdp <- read_dta(file.path(raw_dir, "03_Topic_Data/GDPpc_2023.dta"))

# WBES source rows carry economy names with survey years attached.
names_to_fix <- c("Congo" = "Congo, Rep.", "ElSalvador" = "El Salvador",
                  "Gambia" = "Gambia, The", "Hong Kong SAR China" = "Hong Kong SAR, China",
                  "West Bank And Gaza" = "West Bank and Gaza", "DRC" = "Congo, Dem. Rep.",
                  "Korea Republic" = "Korea, Rep.", "Taiwan China" = "Taiwan, China",
                  "Turkiye" = "Türkiye", "BurkinaFaso" = "Burkina Faso")
survey <- read_dta(file.path(raw_dir, "02_ES/WBES Indicators_economy-level_2025-09-11.dta")) |>
  mutate(economy = str_remove(country, "[0-9]{4}.*$"),
         economy = str_replace_all(economy, set_names(
           unname(names_to_fix), paste0("^", names(names_to_fix), "$")))) |>
  left_join(country_codes, by = "economy", relationship = "many-to-one")
stopifnot(!anyNA(survey$ISOCODE))
survey <- survey |>
  filter(ISOCODE != "IRQ") |>
  select(-country, -economy)
saveRDS(list(expert = expert, credit = credit, wbes = survey, global = global,
             gdp = gdp), "data/raw_inputs.rds")

wbes <- full_join(survey, select(expert, ISOCODE, geo_location_ti),
                  by = "ISOCODE", relationship = "one-to-one") |>
  mutate(
    geolocation_ES = case_when(
      geo_location_ti %in% c(100, 110, 120) ~ 1L,
      geo_location_ti %in% c(130, 200) ~ 2L,
      geo_location_ti %in% c(300, 310, 320) ~ 3L
    ),
    VAT_time_rescale = tax5 * 100 / (100 - tax6),
    in21 = 100 - in21, in18 = 100 - in18,
    tax8 = replace(tax8, ISOCODE %in% c("BHR", "VUT"), NA),
    across(c(tax5, tax6, VAT_time_rescale), ~ replace(.x, ISOCODE %in% c("HKG", "TLS"), NA))
  )

trade <- c("tr18_u", "tr20", "tr24_u", "tr25")
from_zero <- c("fin29", "in2", "in3", "in4")
to_hundred <- c("in18", "in21")
diminishing <- c(
  "bus3", "fin27", "fin26", "fin29", "fin30", "fin32", trade,
  "wk24", "wk25", "wk26", "wk27", "comp2", "comp3", "comp6", "reg9", "tax1",
  "tax4", "tax5", "tax6", "in1", "in9", "in2", "in3", "in4", "in22", "in5",
  "VAT_time_rescale", "reg12", "fin33", "in23", "tr26", "comp9", "disp3", "disp4",
  "disp5", "disp6", "wk28"
)
wbes_measures <- c("bus3", "reg12", "disp3", "disp4", "disp5", "disp6",
                   "fin27", "fin26", "fin33", "fin28", "fin29", "fin30", "fin31",
                   "fin32", trade, "in23", "tr26", "tr19", "wk24", "wk25", "wk26",
                   "wk27", "reg10", "reg11", "tax7", "wk28", "wk1", "comp2", "comp3",
                   "comp4", "comp1", "comp7", "comp5", "comp8", "comp6", "t11",
                   paste0("t11_", 1:6), "t1", "t1_1", "t1_2", "reg9", "gend7",
                   "comp9", "tax1", "tax2", "tax3", "tax4", "tax5", "tax8", "tax6",
                   "VAT_time_rescale", "in1", "in2", "in3", "in4", "in9", "in22",
                   "in21", "in5", "in18")

for (variable in wbes_measures) {
  x <- wbes[[variable]]
  limits <- score_thresholds(x)
  if (variable %in% c("tax7", "tax8")) {
    wbes[[paste0("p_score_", variable)]] <- 100 - probit_score(x, limits[1], limits[2])
    next
  }
  score <- linear_score(x, limits[1], limits[2], trim_outliers(x))
  if (variable %in% trade) {
    score[] <- NA_real_
    for (group in 1:3) {
      rows <- wbes$geolocation_ES %in% group
      y <- x[rows]
      y_limits <- score_thresholds(y)
      score[rows] <- linear_score(y, y_limits[1], y_limits[2], trim_outliers(y))
    }
  } else if (variable %in% from_zero) {
    score <- linear_score(x, 0, limits[2], trim_outliers(x))
  } else if (variable %in% to_hundred) {
    score <- linear_score(x, limits[1], 100, trim_outliers(x))
  } else if (variable == "gend7") {
    score <- linear_score(x, limits[1], 50)
  } else if (variable == "VAT_time_rescale") {
    vat_limits <- score_thresholds(wbes$tax5)
    score <- linear_score(x, vat_limits[1], vat_limits[2])
  }
  wbes[[paste0("l_score_", variable)]] <- if (variable %in% diminishing) 100 - score else score
}
wbes <- wbes |>
  mutate(across(c(l_score_tax5, l_score_tax6, l_score_VAT_time_rescale),
                ~ replace(.x, ISOCODE %in% c("HKG", "TLS"), 100)),
         l_score_tax4 = replace(l_score_tax4, ISOCODE == "HKG", 100),
         p_score_tax8 = replace(p_score_tax8, ISOCODE %in% c("BHR", "VUT"), 100),
         l_score_US_Electricity_Rel = rowMeans(
           pick(l_score_in9, l_score_in2, l_score_in3, l_score_in4), na.rm = TRUE)) |>
  select(-geo_location_ti, -geolocation_ES)

merged <- expert |>
  full_join(wbes, by = "ISOCODE", relationship = "one-to-one",
            suffix = c("", "_wbes")) |>
  inner_join(select(global, -Economy), by = "ISOCODE", relationship = "one-to-one") |>
  inner_join(gdp, by = "ISOCODE", relationship = "one-to-one")
stopifnot(nrow(merged) == 101)
saveRDS(merged, "data/scoring_inputs.rds")
