# Aggregate pillar-scale contributions from either scoring input.
library(dplyr)

aggregate_scores <- function(leaves) {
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
  topics <- topic_pillars |>
    summarise(score = mean(score), .by = all_of(keys[1:3]))
  pillars <- topic_pillars |>
    summarise(score = mean(score), .by = c(economy, iso3, pillar))
  overall <- topic_pillars |>
    summarise(score = mean(score), .by = c(economy, iso3)) |>
    mutate(rank = min_rank(desc(score))) |>
    arrange(rank, economy)
  list(indicator = indicators, subcategory = subcategories,
       category = categories, `topic-pillar` = topic_pillars,
       topic = topics, pillar = pillars, overall = overall)
}
