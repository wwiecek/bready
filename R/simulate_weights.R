# Simulate overall scores from saved indicator contributions and weight changes.
source("R/reweight.R")

prepare_weight_simulation <- function(
    leaves = readRDS("data/subindicator_scores.rds")) {
  scores <- score_with_weights(leaves)
  keys <- c("topic", "pillar", "category_id", "subcategory_id", "indicator_id")
  indicators <- scores$indicator |>
    arrange(across(all_of(keys)), iso3)
  baseline <- scores$overall |>
    mutate(rank = rank(-score, ties.method = "average")) |>
    arrange(iso3)
  taxonomy <- distinct(indicators, across(all_of(keys)))
  n_economies <- nrow(baseline)
  stopifnot(nrow(indicators) == nrow(taxonomy) * n_economies,
            identical(indicators$iso3, rep(baseline$iso3, nrow(taxonomy))))
  points <- leaves |>
    distinct(across(all_of(c(keys, "iso3", "effective_indicator_points")))) |>
    arrange(across(all_of(keys)), iso3)
  stopifnot(identical(select(indicators, all_of(keys), iso3),
                      select(points, all_of(keys), iso3)))
  cells <- distinct(taxonomy, topic, pillar)
  cell <- vctrs::vec_match(select(taxonomy, topic, pillar), cells)

  list(baseline = baseline, taxonomy = taxonomy, cells = cells, cell = cell,
       points = matrix(points$effective_indicator_points, byrow = TRUE,
                       ncol = n_economies),
       contributions = matrix(indicators$score, byrow = TRUE, ncol = n_economies))
}

# The generator receives the data and returns a list of optional multipliers
# (indicator vector or indicator-by-economy matrix) and cell_weights (cell vector).
simulate_scores <- function(data, weight_function, n_sim = 10000L) {
  stopifnot(length(n_sim) == 1L, is.finite(n_sim),
            n_sim >= 1L, n_sim == floor(n_sim))
  scores <- ranks <- matrix(NA_real_, n_sim, nrow(data$baseline),
                            dimnames = list(NULL, data$baseline$iso3))
  for (i in seq_len(n_sim)) {
    weights <- weight_function(data)
    multipliers <- weights$multipliers
    cell_weights <- weights$cell_weights
    contributions <- data$contributions
    if (!is.null(multipliers)) {
      stopifnot(is.numeric(multipliers),
                if (is.matrix(multipliers)) {
                  identical(dim(multipliers), dim(contributions))
                } else {
                  is.null(dim(multipliers)) && length(multipliers) == nrow(contributions)
                },
                all(is.finite(multipliers) & multipliers >= 0))
      contributions <- contributions * multipliers
    }
    if (is.null(cell_weights)) {
      scores[i, ] <- colSums(contributions) / nrow(data$cells)
    } else {
      stopifnot(is.numeric(cell_weights), length(cell_weights) == nrow(data$cells),
                all(is.finite(cell_weights) & cell_weights >= 0), sum(cell_weights) > 0)
      scores[i, ] <- colSums(contributions * cell_weights[data$cell]) /
        sum(cell_weights)
    }
    ranks[i, ] <- rank(-scores[i, ], ties.method = "average")
  }
  list(scores = scores, ranks = ranks)
}
