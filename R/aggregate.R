# Aggregate pillar-scale contributions from either scoring input.
library(dplyr)

aggregate_scores <- function(leaves, cell_weights = NULL) {
  keys <- c("economy", "iso3", "topic", "pillar", "category_id",
            "subcategory_id", "indicator_id")
  stopifnot(!anyNA(leaves[keys]), !anyNA(leaves$contribution))
  indicators <- leaves |>
    summarise(score = sum(contribution), .by = all_of(keys))
  subcategories <- indicators |>
    summarise(score = sum(score), .by = all_of(keys[1:6]))
  categories <- subcategories |>
    summarise(score = sum(score), .by = all_of(keys[1:5]))
  topic_pillars <- categories |>
    summarise(score = sum(score), .by = all_of(keys[1:4]))
  stopifnot(all(count(topic_pillars, iso3)$n == 30L))
  if (is.null(cell_weights)) {
    weighted_cells <- mutate(topic_pillars, weight = 1)
  } else {
    cell_keys <- c("topic", "pillar")
    expected <- distinct(topic_pillars, across(all_of(cell_keys)))
    if (!all(c(cell_keys, "weight") %in% names(cell_weights)) ||
        !is.numeric(cell_weights$weight) ||
        any(!is.finite(cell_weights$weight) | cell_weights$weight < 0) ||
        nrow(cell_weights) != nrow(expected) ||
        nrow(anti_join(expected, cell_weights, by = cell_keys)) > 0) {
      stop("Supply one finite, non-negative weight for each topic–pillar cell.")
    }
    weighted_cells <- left_join(
      topic_pillars, select(cell_weights, all_of(cell_keys), weight),
      by = cell_keys, relationship = "many-to-one"
    )
    if (any(count(cell_weights, topic, wt = weight)$n == 0) ||
        any(count(cell_weights, pillar, wt = weight)$n == 0)) {
      stop("Each topic and pillar needs at least one positive cell weight.")
    }
  }
  topics <- weighted_cells |>
    summarise(score = weighted.mean(score, weight), .by = all_of(keys[1:3]))
  pillars <- weighted_cells |>
    summarise(score = weighted.mean(score, weight), .by = c(economy, iso3, pillar))
  overall <- weighted_cells |>
    summarise(score = weighted.mean(score, weight), .by = c(economy, iso3)) |>
    mutate(rank = min_rank(desc(score))) |>
    arrange(rank, economy)
  list(indicator = indicators, subcategory = subcategories,
       category = categories, `topic-pillar` = topic_pillars,
       topic = topics, pillar = pillars, overall = overall)
}
