# Run and save the B-READY group-removal experiments from scored 2025 data.
library(dplyr)
source("R/simulate_weights.R")
source("R/drop_groups.R")
source("R/summarise_simulations.R")

run_drop_experiments <- function(n_sim = 10000L, seed = 202512L,
                                 output_dir = "data/group-drop",
                                 experiments = tibble(
                                   experiment = paste0("A", 0:7),
                                   level = c("indicator", "subcategory", "category",
                                             "topic", "topic", "pillar",
                                             "topic_pillar", "topic_pillar"),
                                   remove = c(NA_integer_, NA_integer_, NA_integer_,
                                              1L, 2L, 1L, 1L, 2L),
                                   proportion = 0.2,
                                   rounding = "cell"
                                 )) {
  stopifnot(length(n_sim) == 1L, is.finite(n_sim),
            n_sim >= 2L, n_sim == floor(n_sim))
  leaves <- readRDS("data/subindicator_scores.rds")
  data <- prepare_weight_simulation(leaves)
  nominal <- nominal_indicator_points(leaves, data$taxonomy)
  weights <- prepare_group_weights(data, nominal)
  stopifnot(all(abs(weights$cell_points - 100) < 1e-8))

  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  overview <- vector("list", nrow(experiments))

  for (experiment in seq_len(nrow(experiments))) {
    id <- experiments$experiment[experiment]
    level <- experiments$level[experiment]
    remove <- experiments$remove[experiment]
    proportion <- experiments$proportion[experiment]
    rounding <- experiments$rounding[experiment]
    group <- weights$groups[[level]]
    random <- is.na(remove)
    if (random) {
      set.seed(seed)
      combinations <- NULL
      n_draws <- n_sim
      cell_counts <- data$cells[as.integer(names(group$by_cell)), ] |>
        mutate(eligible_groups = unname(lengths(group$by_cell)))
      if (rounding == "cell") {
        cell_counts$removed_groups <- round(proportion * cell_counts$eligible_groups)
      } else {
        cell_counts <- mutate(cell_counts,
                              min_removed = floor(proportion * eligible_groups),
                              max_removed = ceiling(proportion * eligible_groups))
      }
    } else {
      combinations <- combn(group$eligible, remove, simplify = FALSE)
      n_draws <- length(combinations)
      cell_counts <- NULL
    }

    selection <- vector("list", n_draws)
    draw <- 0L
    results <- simulate_scores(data, function(data) {
      draw <<- draw + 1L
      replacement <- drop_groups(weights, level, proportion,
                                 groups = combinations[[draw]], rounding = rounding)
      removed <- replacement$dropped
      selection[[draw]] <<- list(
        groups = replacement$selected,
        indicators = sum(nominal[removed] > 0),
        points = sum(nominal[removed])
      )
      replacement
    }, n_draws)
    stopifnot(all(is.finite(results$scores)), all(is.finite(results$ranks)))

    selection <- tibble(
      draw = seq_len(n_draws),
      groups = lapply(selection, "[[", "groups"),
      groups_removed = lengths(groups),
      indicators_removed = vapply(selection, "[[", numeric(1), "indicators"),
      nominal_points_removed = vapply(selection, "[[", numeric(1), "points"),
      indicator_fraction_removed = indicators_removed / sum(nominal > 0),
      weight_fraction_removed = nominal_points_removed / sum(nominal)
    )
    if (!random) {
      group_labels <- if (level == "topic_pillar") {
        paste0(group$keys$topic, "/P", group$keys$pillar)
      } else {
        group$keys[[level]]
      }
      selection$scenario <- vapply(selection$groups, function(rows) {
        paste(group_labels[rows], collapse = " + ")
      }, character(1))
      rownames(results$scores) <- rownames(results$ranks) <- selection$scenario
    }
    summary <- summarise_simulations(results, data$baseline)
    saveRDS(list(experiment = id, level = level, method = if (random) "sampled" else "enumerated",
                 target_proportion = if (random) proportion else remove / length(group$eligible),
                 rounding = if (random) rounding else NULL,
                 seed = if (random) seed else NULL, baseline = data$baseline,
                 groups = mutate(group$keys, group_id = row_number(), .before = 1),
                 cell_counts = cell_counts, selection = selection,
                 results = results, summary = summary),
            file.path(output_dir, paste0(id, ".rds")))

    overview[[experiment]] <- selection |>
      summarise(indicator_fraction_mean = mean(indicator_fraction_removed),
                indicator_fraction_min = min(indicator_fraction_removed),
                indicator_fraction_max = max(indicator_fraction_removed),
                weight_fraction_mean = mean(weight_fraction_removed),
                weight_fraction_min = min(weight_fraction_removed),
                weight_fraction_max = max(weight_fraction_removed)) |>
      bind_cols(summary$overall) |>
      mutate(experiment = id, level = level, draws = n_draws, .before = 1)
    message(sprintf("%s: saved %s %s draws", id, n_draws, level))
  }
  overview <- bind_rows(overview)
  write.csv(overview, file.path(output_dir, "overview.csv"), row.names = FALSE)
  invisible(overview)
}

run_drop_variants <- function(n_sim = 10000L, seed = 202512L,
                              output_dir = "data/group-drop/variants") {
  experiments <- tidyr::expand_grid(
    id = c("A0", "A1", "A2"), percent = c(10L, 30L, 40L)
  ) |>
    filter(id != "A2" | percent != 10L) |>
    transmute(experiment = paste(id, percent, sep = "-"),
              level = recode(id, A0 = "indicator", A1 = "subcategory",
                             A2 = "category"),
              remove = NA_integer_, proportion = percent / 100,
              rounding = "total")
  run_drop_experiments(n_sim, seed, output_dir, experiments)
}
