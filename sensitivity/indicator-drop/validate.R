# Run before the full simulation, with prepared inputs from run.R.

baseline <- simulation_data$baseline
original <- readRDS("data/raw_scores.rds")$overall |> arrange(iso3)
unchanged <- simulate_scores(simulation_data, function(data) {
  drop_indicators(drop_weights, proportion = 0)
}, n_sim = 1L)
stopifnot(identical(original$iso3, baseline$iso3),
          max(abs(original$score - baseline$score)) < 1e-10,
          max(abs(unchanged$scores[1, ] - baseline$score)) < 1e-10,
          all(unchanged$ranks[1, ] == baseline$rank))

# With the observed availability, every initially positive cell can retain
# at least one positive indicator under any draw of the specified size.
n_removed <- round(0.2 * lengths(drop_weights$eligible))
available <- rowsum(1L * (drop_weights$points > 0), simulation_data$cell,
                    reorder = FALSE)
stopifnot(all(available == 0 | available > as.vector(n_removed)))

# Compare the fast scorer with the existing leaf-level aggregation.
leaves <- leaves |>
  left_join(mutate(simulation_data$taxonomy, indicator_row = row_number()),
            by = names(simulation_data$taxonomy), relationship = "many-to-one")
leaf_index <- cbind(leaves$indicator_row, match(leaves$iso3, baseline$iso3))
check_draw <- function(draw) {
  stopifnot(length(unique(draw$dropped)) == sum(n_removed),
            all(tabulate(simulation_data$cell[draw$dropped], nbins = 30) == n_removed),
            all(draw$multipliers[draw$dropped, ] == 0))
  points <- drop_weights$points * draw$multipliers
  subcategory <- rowsum(points, drop_weights$subcategory, reorder = FALSE)
  category <- rowsum(subcategory, drop_weights$category, reorder = FALSE)
  cell <- rowsum(category, drop_weights$category_cell, reorder = FALSE)
  stopifnot(all(points[drop_weights$points == 0] == 0),
            all(points[-draw$dropped, ][drop_weights$points[-draw$dropped, ] > 0] > 0),
            max(abs(cell - drop_weights$cell_points)) < 1e-10)

  # At each level the remaining children share the parent in proportion
  # to their baseline weights, including when a sibling disappears.
  for (level in list(
    list(points, drop_weights$points, subcategory, drop_weights$subcategory),
    list(subcategory, drop_weights$subcategory_points, category, drop_weights$category),
    list(category, drop_weights$category_points, cell, drop_weights$category_cell)
  )) {
    surviving <- level[[2]] * (level[[1]] > 0)
    available <- rowsum(surviving, level[[4]], reorder = FALSE)
    scale <- level[[3]] / (available + (available == 0))
    stopifnot(max(abs(level[[1]] - surviving * scale[level[[4]], ])) < 1e-10)
  }

  # Vary the cell weights here to verify the generic scorer's second input.
  draw$cell_weights <- seq_len(nrow(simulation_data$cells))
  reference <- score_with_weights(
    leaves, leaves$effective_pillar_points * draw$multipliers[leaf_index],
    mutate(simulation_data$cells, weight = draw$cell_weights)
  )$overall |> arrange(iso3)
  fast <- simulate_scores(simulation_data, function(data) draw, n_sim = 1L)
  stopifnot(max(abs(fast$scores[1, ] - reference$score)) < 1e-10,
            all(fast$ranks[1, ] == rank(-reference$score)))
  c(empty_subcategories = sum(subcategory == 0 & drop_weights$subcategory_points > 0),
    empty_categories = sum(category == 0 & drop_weights$category_points > 0))
}
set.seed(seed)
checked <- replicate(12, check_draw(drop_indicators(drop_weights)))
stopifnot(all(rowSums(checked) > 0))
pilot <- system.time({
  trial <- simulate_scores(simulation_data, weight_function, n_sim = 100L)
})
stopifnot(all(is.finite(trial$scores)), all(is.finite(trial$ranks)))
message(sprintf("Validation passed. 100 pilot draws took %.2f seconds.", pilot[["elapsed"]]))
