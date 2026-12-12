# Keep the original indicator-drop analysis on economy-specific effective points.
source("R/drop_groups.R")

prepare_indicator_drop <- function(data) {
  weights <- prepare_group_weights(data, data$points)
  weights$eligible <- weights$groups$indicator$by_cell
  weights
}

drop_indicators <- function(weights, proportion = 0.2) {
  drop_groups(weights, "indicator", proportion)
}
