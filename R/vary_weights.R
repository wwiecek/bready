# Perturb local nominal weights and translate them for the existing scorer.
source("R/drop_groups.R")

prepare_weight_uncertainty <- function(data, nominal) {
  hierarchy <- prepare_group_weights(data, nominal)
  topics <- hierarchy$groups$topic$keys
  keys <- list(topic = topics, pillar = data$cells,
               category = hierarchy$groups$category$keys,
               subcategory = hierarchy$groups$subcategory$keys,
               indicator = data$taxonomy)
  parent <- list(topic = rep(1L, nrow(topics)),
                 pillar = match(data$cells$topic, topics$topic),
                 category = hierarchy$category_cell,
                 subcategory = hierarchy$category,
                 indicator = hierarchy$subcategory)
  points <- list(topic = rep(1, nrow(topics)), pillar = rep(1, nrow(data$cells)),
                 category = as.vector(hierarchy$category_points),
                 subcategory = as.vector(hierarchy$subcategory_points),
                 indicator = nominal)
  baseline <- Map(function(w, p) {
    total <- as.vector(rowsum(w, p))
    stopifnot(all(total > 0))
    w / total[p]
  }, points, parent)
  within_cell <- nominal / as.vector(hierarchy$cell_points)[data$cell]
  list(keys = keys, parent = parent, baseline = baseline,
       indicator_cell = data$cell, within_cell = within_cell)
}

vary_weights <- function(weights, sigma_by_level) {
  levels <- names(weights$baseline)
  stopifnot(is.numeric(sigma_by_level), !anyDuplicated(names(sigma_by_level)),
            setequal(names(sigma_by_level), levels),
            all(is.finite(sigma_by_level) & sigma_by_level >= 0))
  local <- Map(function(w, parent, sigma) {
    if (sigma == 0) return(w)
    perturbed <- w * exp(rnorm(length(w), sd = sigma))
    perturbed / as.vector(rowsum(perturbed, parent))[parent]
  }, weights$baseline, weights$parent, as.list(sigma_by_level[levels]))

  parent <- weights$parent
  cell_weights <- local$topic[parent$pillar] * local$pillar
  subcategory_in_cell <- local$category[parent$subcategory] * local$subcategory
  indicator_in_cell <- subcategory_in_cell[parent$indicator] * local$indicator
  list(
    multipliers = indicator_in_cell / replace(weights$within_cell,
                                              weights$within_cell == 0, 1),
    cell_weights = cell_weights,
    local_weights = local,
    overall_weights = indicator_in_cell * cell_weights[weights$indicator_cell]
  )
}
