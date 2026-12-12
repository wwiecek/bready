# Validate the R aggregation using published indicator contributions.
library(tidyverse)
source("R/aggregate.R")

published <- readRDS("data/published.rds")
leaves <- published$scores |>
  filter(level == "indicator") |>
  transmute(economy, iso3, topic, pillar, category_id, subcategory_id,
            indicator_id = column, indicator_name = label,
            contribution = official)
stopifnot(!anyDuplicated(leaves[c("iso3", "topic", "indicator_id")]))
scores <- aggregate_scores(leaves)
checks <- imap(scores[c("subcategory", "category", "topic-pillar", "topic",
                        "pillar")], function(calculated, level_name) {
  reference <- if (level_name == "pillar") published$pillars else
    filter(published$scores, level == level_name)
  keys <- setdiff(names(calculated), c("score", "economy"))
  full_join(calculated, select(reference, all_of(keys), official),
            by = keys, relationship = "one-to-one") |>
    mutate(level = level_name, difference = score - official)
}) |>
  list_rbind()

validation <- checks |>
  summarise(comparisons = n(), unmatched = sum(is.na(difference)),
            above_tolerance = sum(abs(difference) > 1e-8, na.rm = TRUE),
            max_abs_difference = max(abs(difference), na.rm = TRUE),
            .by = level)

saveRDS(leaves, "data/published_indicators.rds")
saveRDS(scores, "data/aggregate_scores.rds")
saveRDS(checks, "data/aggregation_checks.rds")
print(validation)
stopifnot(all(validation$unmatched == 0L))

# Crosswalk by hierarchy and label. These ten headings were edited or truncated
# in the publication workbook. Column numbers refer to the topic sheets.
label_changes <- tribble(
  ~topic, ~indicator_id, ~column,
  "BL", "BL_Indic_97", "...130",
  "BL", "BL_Indic_98", "...131",
  "LABOR", "L_Indic_45", "...59",
  "LABOR", "L_Indic_59", "...83",
  "IT", "IT_Indic_66", "...76",
  "IT", "IT_Indic_112", "...110",
  "DR", "DR_Indic_17", "...26",
  "MC", "MC_C_Indic_23", "...23",
  "MC", "MC_C_Indic_44", "...121",
  "MC", "MC_C_Indic_52", "...133"
)
hierarchy <- readRDS("data/hierarchy.rds")
subindicators <- readRDS("data/subindicator_scores.rds")
normalise_label <- function(x) str_remove_all(str_to_lower(x), "[^a-z0-9]")
id_keys <- c("topic", "pillar", "category_id", "subcategory_id")
book_index <- leaves |>
  distinct(across(all_of(id_keys)), column = indicator_id, indicator_name) |>
  mutate(label_key = normalise_label(indicator_name))
template_index <- hierarchy |>
  distinct(across(all_of(id_keys)), indicator_id, indicator_name) |>
  mutate(label_key = normalise_label(indicator_name))
crosswalk <- template_index |>
  left_join(select(book_index, -indicator_name), by = c(id_keys, "label_key"),
            relationship = "one-to-one") |>
  rows_update(label_changes, by = c("topic", "indicator_id"))
stopifnot(!anyNA(crosswalk$column),
          !anyDuplicated(crosswalk[c("topic", "column")]),
          nrow(crosswalk) == nrow(book_index))
saveRDS(crosswalk, "data/indicator_crosswalk.rds")

raw_scores <- aggregate_scores(subindicators)
indicator_checks <- raw_scores$indicator |>
  left_join(select(crosswalk, all_of(id_keys), indicator_id, column, indicator_name),
            by = c(id_keys, "indicator_id"), relationship = "many-to-one") |>
  left_join(select(leaves, iso3, topic, column = indicator_id, official = contribution),
            by = c("iso3", "topic", "column"), relationship = "one-to-one") |>
  mutate(level = "indicator", difference = score - official)

raw_checks <- imap(raw_scores[c("subcategory", "category", "topic-pillar",
                                "topic", "pillar")], function(calculated, level_name) {
  keys <- setdiff(names(calculated), c("score", "economy"))
  reference <- checks |>
    filter(level == level_name) |>
    select(all_of(keys), official)
  full_join(calculated, reference, by = keys, relationship = "one-to-one") |>
    mutate(level = level_name, difference = score - official)
}) |>
  list_rbind() |>
  bind_rows(indicator_checks)
stopifnot(!anyNA(raw_checks$difference))

print(raw_checks |>
        filter(level == "indicator") |>
        summarise(comparisons = n(), differences = sum(abs(difference) > 1e-8),
                  max_error = max(abs(difference)), .by = topic))
saveRDS(raw_scores, "data/raw_scores.rds")
saveRDS(raw_checks, "data/raw_score_checks.rds")

# The report prints these three means to two decimal places.
pillar_means <- raw_scores$pillar |>
  summarise(mean_score = mean(score), .by = pillar) |>
  arrange(pillar)
stopifnot(
  all(abs(checks$difference) <= 1e-8),
  all(abs(raw_checks$difference) <= 1e-8),
  identical(round(pillar_means$mean_score, 2), c(66.32, 53.97, 60.03)),
  identical(raw_scores$overall$iso3, scores$overall$iso3)
)
