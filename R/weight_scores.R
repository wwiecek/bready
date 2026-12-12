# Apply the economy-specific adjustments in the official *_scoring_sub.do files.
library(tidyverse)

hierarchy <- readRDS("data/hierarchy.rds")
results <- readRDS("data/topic_scoring.rds")
published <- readRDS("data/published.rds")
inputs <- readRDS("data/scoring_inputs.rds")
economies <- distinct(published$pillars, iso3, economy)

subindicators <- crossing(economies, hierarchy) |>
  left_join(list_rbind(map(results, "scores")), by = c("iso3", "subindicator_id"),
            relationship = "one-to-one") |>
  left_join(select(inputs, iso3 = ISOCODE, geolocation_value, wtostatus_value,
                   geo_location_ti), by = "iso3", relationship = "many-to-one") |>
  mutate(rule_available = !subindicator_id %in% unlist(map(results, "absent")),
         score = if_else(pillar == 3 & topic %in% c("US", "LABOR", "FS", "IT", "MC"),
                         score / 100, score),
         active = !is.na(score),
         tax_number = as.integer(str_match(subindicator_id, "^T_Indic_(\\d+)")[, 2]),
         tax_part = str_sub(subindicator_id, -1),
         trade_number = as.integer(str_match(indicator_id, "^IT_Indic_(\\d+)$")[, 2]))

# Missing-score redistribution within operational-efficiency groups.
subindicators <- subindicators |>
  mutate(
    category_available = sum(active),
    category_count = n(),
    labor_available = sum(active & subcategory_id == "3.2.2"),
    .by = c(iso3, topic, pillar, category_id)
  ) |>
  mutate(
    subcategory_available = sum(active),
    subcategory_count = n(),
    fs_count = n_distinct(indicator_id),
    fs_missing = sum(!active),
    .by = c(iso3, topic, pillar, category_id, subcategory_id)
  ) |>
  mutate(
    missing_trade = sum(!active & trade_number %in% c(155, 156, 159)),
    .by = c(iso3, topic)
  ) |>
  mutate(
    missing_multiplier = case_when(
      pillar != 3 ~ 1,
      topic %in% c("BL", "IT", "TAXATION") & category_available > 0 ~
        category_count / category_available,
      topic == "US" & category_available > 0 ~ 3 / category_available,
      topic == "LABOR" & subcategory_id == "3.2.2" & labor_available > 0 ~
        2 / labor_available,
      topic == "MC" & subcategory_id %in% paste0("3.2.", 1:4) &
        subcategory_available > 0 ~ 2 / subcategory_available,
      topic == "FS" & subcategory_id != "3.1.2" & fs_missing < fs_count ~
        fs_count / (fs_count - fs_missing),
      TRUE ~ 1
    ),
    tax_multiplier = case_when(
      iso3 %in% c("BHR", "VUT") & tax_number %in% 15:17 & tax_part == "a" ~ 0,
      iso3 %in% c("BHR", "VUT") & tax_number %in% 15:17 & tax_part %in% c("b", "c") ~ 3/2,
      iso3 == "HKG" & tax_number %in% 15:17 & tax_part == "b" ~ 0,
      iso3 == "HKG" & tax_number %in% 15:17 & tax_part %in% c("a", "c") ~ 3/2,
      iso3 == "TLS" & tax_number == 17 & tax_part == "b" ~ 0,
      iso3 == "TLS" & tax_number == 17 & tax_part %in% c("a", "c") ~ 3/2,
      iso3 == "HKG" & tax_number %in% 5:6 ~ 2,
      iso3 == "HKG" & tax_number %in% 7:8 ~ 0,
      iso3 == "TLS" & tax_number %in% 5:7 ~ 4/3,
      iso3 == "TLS" & tax_number == 8 ~ 0,
      TRUE ~ 1
    ),
    trade_multiplier = case_when(
      topic != "IT" ~ 1,
      pillar == 3 & missing_trade == 3 ~ 5/3,
      pillar == 3 & missing_trade == 2 ~ 10/7,
      geolocation_value == 300 &
        trade_number %in% c(2, 4:6, 13:14, 41, 43, 57:62) ~ 24/20,
      (is.na(wtostatus_value) | wtostatus_value != 1) &
        trade_number %in% 30:40 ~ 11/10,
      geolocation_value == 300 & trade_number %in% 69:87 ~ 44/38,
      geo_location_ti %in% c(300, 320) &
        trade_number %in% c(125:126, 128:133) ~ 9/8,
      geolocation_value %in% c(130, 200) & trade_number %in% c(142:143, 147:148) ~ 7/4,
      iso3 == "CZE" & trade_number %in% c(128:129, 131:133) ~ 9/5,
      geolocation_value == 300 &
        trade_number %in% c(15:23, 25:28, 95:102) ~ 30/29,
      TRUE ~ 1
    ),
    adjusted_pillar_points = if_else(topic == "IT",
                                      flexibility_points + benefits_points,
                                      pillar_points) *
      missing_multiplier * tax_multiplier * trade_multiplier,
    effective_pillar_points = if_else(active, coalesce(adjusted_pillar_points, 0), 0),
    effective_overall_weight = effective_pillar_points / 3000,
    contribution = if_else(rule_available,
                           coalesce(score * effective_pillar_points, 0), NA_real_)
  ) |>
  mutate(effective_indicator_points = sum(effective_pillar_points),
         .by = c(iso3, topic, pillar, category_id, subcategory_id, indicator_id)) |>
  mutate(effective_subcategory_points = sum(effective_pillar_points),
         .by = c(iso3, topic, pillar, category_id, subcategory_id)) |>
  mutate(effective_category_points = sum(effective_pillar_points),
         .by = c(iso3, topic, pillar, category_id)) |>
  mutate(effective_subindicator_weight = if_else(effective_indicator_points > 0,
           effective_pillar_points / effective_indicator_points, 0),
         effective_indicator_weight = if_else(effective_subcategory_points > 0,
           effective_indicator_points / effective_subcategory_points, 0),
         effective_subcategory_weight = if_else(effective_category_points > 0,
           effective_subcategory_points / effective_category_points, 0),
         effective_category_weight = effective_category_points / 100) |>
  select(-geolocation_value, -wtostatus_value, -geo_location_ti, -active,
         -category_available, -category_count, -labor_available, -subcategory_available,
         -subcategory_count, -fs_count, -fs_missing, -missing_trade,
         -tax_number, -tax_part, -trade_number)

saveRDS(subindicators, "data/subindicator_scores.rds")
