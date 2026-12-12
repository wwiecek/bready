# Read the official scoring template and publication workbooks.
library(tidyverse)
library(haven)
library(readxl)

dir.create("data", showWarnings = FALSE)
package_dir <- "inputs/package/FR_WLD_2025_523/Reproducibility package"
score_workbook <- "inputs/published/01_B-READY-2025-PILLAR-TOPIC-SCORES.xlsx"
topic_codes <- c("BE", "BL", "US", "LABOR", "FS", "IT", "TAXATION", "DR",
                 "MC", "BI")
topic_sheets <- excel_sheets(score_workbook)[-(1:2)]
topics <- tibble(topic = topic_codes,
                 topic_name = str_replace_all(str_sub(topic_sheets, 4), "_", " "))
pillars <- c("Regulatory Framework", "Public Services", "Operational Efficiency")

hierarchy <- read_dta(file.path(
  package_dir, "02_Scoring_Template/B_Ready_Overall_Template_Subindicator.dta"
)) |>
  transmute(
    topic = str_remove(str_to_upper(topic), "_SUBINDICATOR$"),
    pillar = as.integer(str_extract(str_trim(Pillar), "^\\d")),
    category_id = str_extract(str_trim(Category), "^[0-9]+(?:[.][0-9]+)+"),
    category_name = str_squish(Category),
    subcategory_id = str_extract(str_trim(Subcategory), "^[0-9]+(?:[.][0-9]+)+"),
    subcategory_name = str_squish(Subcategory),
    indicator_id = Indicator_Technical_Name, indicator_name = str_squish(Indicator),
    subindicator_id = SubIndic_Var, ordering,
    raw_points = Total_Points, pillar_points = Rescaled_Total_Points,
    flexibility_points = Rescaled_Points_FF, benefits_points = Rescaled_Points_SB,
    template_subcategory_points = Subcategory_weight,
    source_variables = str_squish(SuSo_Variables), operator = Logical_Operator,
    scoring_rule = Coding_Approach, stata_code = STATA_Code, indicator_type
  ) |>
  arrange(match(topic, topic_codes), ordering) |>
  mutate(template_overall_weight = coalesce(pillar_points, 0) / 3000) |>
  mutate(indicator_points = sum(pillar_points, na.rm = TRUE),
         .by = c(topic, pillar, category_id, subcategory_id, indicator_id)) |>
  mutate(subcategory_points = sum(pillar_points, na.rm = TRUE),
         .by = c(topic, pillar, category_id, subcategory_id)) |>
  mutate(category_points = sum(pillar_points, na.rm = TRUE), .by = c(topic, pillar, category_id)) |>
  mutate(subindicator_weight = if_else(indicator_points > 0,
                                        coalesce(pillar_points, 0) / indicator_points, 0),
         indicator_weight = indicator_points / subcategory_points,
         subcategory_weight = subcategory_points / category_points,
         category_weight = category_points / 100)

published_pillars <- read_excel(score_workbook, 2) |>
  set_names(c("economy", "iso3", pillars)) |>
  filter(str_detect(iso3, "^[A-Z]{3}$")) |>
  pivot_longer(all_of(pillars), names_to = "pillar_name", values_to = "official") |>
  mutate(pillar = match(pillar_name, pillars))

published <- map2(topic_sheets, topic_codes, function(sheet, topic_code) {
  cells <- read_excel(score_workbook, sheet, col_names = FALSE,
                      col_types = "text", .name_repair = "unique_quiet")
  header <- tibble(
    column = names(cells)[-(1:2)],
    pillar = as.integer(str_match(unlist(cells[1, -(1:2)]), "Pillar (\\d)")[, 2]),
    category_id = str_extract(unlist(cells[2, -(1:2)]), "^[0-9]+(?:[.][0-9]+)+"),
    subcategory_id = str_extract(unlist(cells[3, -(1:2)]), "^[0-9]+(?:[.][0-9]+)+"),
    label = str_squish(unlist(cells[4, -(1:2)]))
  ) |>
    mutate(level = case_when(
      is.na(pillar) ~ "topic",
      is.na(category_id) ~ "topic-pillar",
      is.na(subcategory_id) ~ "category",
      str_detect(label, "^Subcategory .* Overall$") ~ "subcategory",
      TRUE ~ "indicator"
    ))
  stopifnot(!anyNA(header$label))
  cells[-(1:4), ] |>
    rename(economy = 1, iso3 = 2) |>
    filter(iso3 %in% published_pillars$iso3) |>
    pivot_longer(-c(economy, iso3), names_to = "column", values_to = "cell") |>
    left_join(header, by = "column", relationship = "many-to-one") |>
    mutate(topic = topic_code,
           official = as.numeric(replace(cell, cell %in% c("-", "N/A", "NA"), NA)))
}) |>
  list_rbind()

taxonomy <- read_dta(file.path(package_dir,
                               "01_Raw/03_Topic_Data/B-READY 2025 Report_Taxonomy.dta"))
stopifnot(n_distinct(published_pillars$iso3) == 101L,
          nrow(published_pillars) == 303L,
          !anyDuplicated(hierarchy$subindicator_id),
          n_distinct(published$topic) == 10L)
saveRDS(hierarchy, "data/hierarchy.rds")
saveRDS(list(scores = published, pillars = published_pillars,
             topics = topics, taxonomy = taxonomy), "data/published.rds")
