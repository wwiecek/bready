# Validate and run the four hierarchical weight uncertainty specifications.
library(dplyr)
source("R/simulate_weights.R")
source("R/vary_weights.R")
source("R/summarise_simulations.R")

run_weight_uncertainty <- function(n_sim = 10000L, seed = 202513L,
                                    output_dir = "data/weight-uncertainty") {
  stopifnot(length(n_sim) == 1L, is.finite(n_sim),
            n_sim >= 2L, n_sim == floor(n_sim))
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  leaves <- readRDS("data/subindicator_scores.rds")
  data <- prepare_weight_simulation(leaves)
  weights <- prepare_weight_uncertainty(
    data, nominal_indicator_points(leaves, data$taxonomy)
  )

  levels <- names(weights$baseline)
  sigma <- log(c(mild = 1.5, moderate = 2, strong = 4)) / 1.96
  scenarios <- list(
    B1 = setNames(rep(sigma[["mild"]], 5), levels),
    B2 = setNames(rep(sigma[["moderate"]], 5), levels),
    B3 = setNames(rep(sigma[["strong"]], 5), levels),
    B4 = setNames(unname(sigma[c("strong", "strong", "moderate", "moderate", "mild")]),
                  levels)
  )

  # Check the shared vector and every normalisation before retaining each draw.
  validate <- function(draw) {
    for (level in levels) {
      w <- draw$local_weights[[level]]
      positive <- weights$baseline[[level]] > 0
      stopifnot(all(w[!positive] == 0), all(w[positive] > 0),
                max(abs(rowsum(w, weights$parent[[level]]) - 1)) < 1e-12)
    }
    stopifnot(is.null(dim(draw$multipliers)), is.null(dim(draw$cell_weights)),
              abs(sum(draw$overall_weights) - 1) < 1e-12,
              all(draw$overall_weights[weights$within_cell == 0] == 0))
  }
  unchanged <- vary_weights(weights, setNames(rep(0, length(levels)), levels))
  validate(unchanged)
  baseline <- simulate_scores(data, function(data) unchanged, 1L)
  stopifnot(max(abs(baseline$scores[1, ] - data$baseline$score)) < 1e-10,
            all(baseline$ranks[1, ] == data$baseline$rank))

  for (id in names(scenarios)) {
    scenario_seed <- seed + match(id, names(scenarios)) - 1L
    set.seed(scenario_seed)
    sampled <- lapply(weights$baseline, function(w) {
      matrix(NA_real_, nrow = n_sim, ncol = length(w))
    })
    draw_index <- 0L
    results <- simulate_scores(data, function(data) {
      draw <- vary_weights(weights, scenarios[[id]])
      validate(draw)
      draw_index <<- draw_index + 1L
      for (level in levels) {
        sampled[[level]][draw_index, ] <<- draw$local_weights[[level]]
      }
      draw
    }, n_sim)
    summary <- summarise_simulations(results, data$baseline)
    saveRDS(list(experiment = id, method = "Monte Carlo",
                 seed = scenario_seed, sigma = scenarios[[id]],
                 baseline = data$baseline, results = results, summary = summary),
            file.path(output_dir, paste0(id, ".rds")))
    saveRDS(list(experiment = id, seed = scenario_seed, sigma = scenarios[[id]],
                 draws = sampled, keys = weights$keys, parent = weights$parent,
                 baseline = weights$baseline),
            file.path(output_dir, paste0(id, "-weights.rds")), compress = "gzip")
    message(sprintf("%s saved %s score and weight draws.", id, n_sim))
  }
  invisible(scenarios)
}
