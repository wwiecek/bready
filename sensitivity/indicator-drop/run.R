# Validate the weighting rule, run B-READY 2025 simulations and save results.
library(dplyr)
source("R/simulate_weights.R")
source("sensitivity/indicator-drop/drop_indicators.R")
source("R/summarise_simulations.R")

seed <- 202512L
n_sim <- 10000L
leaves <- readRDS("data/subindicator_scores.rds")
simulation_data <- prepare_weight_simulation(leaves)
drop_weights <- prepare_indicator_drop(simulation_data)
weight_function <- function(data) drop_indicators(drop_weights)

source("sensitivity/indicator-drop/validate.R", local = TRUE)

set.seed(seed)
elapsed <- system.time({
  results <- simulate_scores(simulation_data, weight_function, n_sim)
})
stopifnot(all(is.finite(results$scores)), all(is.finite(results$ranks)))
summary <- summarise_simulations(results, simulation_data$baseline)
selection <- simulation_data$cells |>
  mutate(eligible = unname(lengths(drop_weights$eligible)),
         removed = unname(n_removed))
dir.create("data/indicator-drop", showWarnings = FALSE)
saveRDS(list(results = results, baseline = simulation_data$baseline,
             seed = seed, selection = selection),
        "data/indicator-drop/draws.rds")
saveRDS(summary, "data/indicator-drop/summary.rds")
message(sprintf("Saved %s draws in %.1f seconds.", n_sim, elapsed[["elapsed"]]))
