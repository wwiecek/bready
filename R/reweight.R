# Reuse saved subindicator scores with replacement weights.
source("R/aggregate.R")

score_with_weights <- function(
    leaves = readRDS("data/subindicator_scores.rds"),
    pillar_points = leaves$effective_pillar_points,
    cell_weights = NULL) {
  if (is.function(pillar_points)) pillar_points <- pillar_points(leaves)
  if (!is.numeric(pillar_points) || length(pillar_points) != nrow(leaves) ||
      any(!is.finite(pillar_points) | pillar_points < 0)) {
    stop("Supply one finite, non-negative point weight per subindicator row.")
  }
  stopifnot(all(leaves$rule_available),
            !anyDuplicated(leaves[c("iso3", "subindicator_id")]))
  leaves$contribution <- coalesce(leaves$score, 0) * pillar_points
  aggregate_scores(leaves, cell_weights = cell_weights)
}
