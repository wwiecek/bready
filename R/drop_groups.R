# Prepare hierarchy budgets and remove groups by sampling or explicit selection.

nominal_indicator_points <- function(leaves, taxonomy) {
  keys <- names(taxonomy)
  nominal <- leaves |>
    distinct(across(all_of(keys)), subindicator_id, pillar_points,
             flexibility_points, benefits_points) |>
    mutate(points = if_else(topic == "IT", flexibility_points + benefits_points,
                            pillar_points)) |>
    summarise(points = sum(points, na.rm = TRUE), .by = all_of(keys))
  left_join(taxonomy, nominal, by = keys, relationship = "one-to-one")$points
}

prepare_group_weights <- function(data, points) {
  common <- is.null(dim(points))
  if (common) points <- matrix(points, ncol = 1)
  taxonomy <- data$taxonomy
  stopifnot(is.numeric(points), nrow(points) == nrow(taxonomy),
            all(is.finite(points) & points >= 0))
  categories <- distinct(taxonomy, topic, pillar, category_id)
  subcategories <- distinct(taxonomy, topic, pillar, category_id, subcategory_id)
  category <- vctrs::vec_match(select(subcategories, names(categories)), categories)
  subcategory <- vctrs::vec_match(select(taxonomy, names(subcategories)), subcategories)
  category_cell <- vctrs::vec_match(select(categories, topic, pillar), data$cells)
  subcategory_points <- rowsum(points, subcategory, reorder = FALSE)
  category_points <- rowsum(subcategory_points, category, reorder = FALSE)
  cell_points <- rowsum(category_points, category_cell, reorder = FALSE)

  eligible <- rowSums(points) > 0
  groups <- list(indicator = taxonomy, subcategory = subcategories,
                 category = categories, topic = distinct(data$cells, topic),
                 pillar = distinct(data$cells, pillar), topic_pillar = data$cells)
  groups <- Map(function(keys, level) {
    indicator_group <- vctrs::vec_match(select(taxonomy, names(keys)), keys)
    active <- sort(unique(indicator_group[eligible]))
    by_cell <- if (level %in% c("indicator", "subcategory", "category")) {
      cell <- vctrs::vec_match(select(keys, topic, pillar), data$cells)
      split(active, cell[active])
    } else {
      list(active)
    }
    list(keys = keys, indicator_group = indicator_group,
         eligible = active, by_cell = by_cell)
  }, groups, names(groups))
  list(points = points, common = common, cells = data$cells, groups = groups,
       subcategory = subcategory, category = category, category_cell = category_cell,
       subcategory_points = subcategory_points, category_points = category_points,
       cell_points = cell_points)
}

# Supply group row numbers to specify an exact removal instead of sampling.
drop_groups <- function(weights, level, proportion = 0.2, groups = NULL,
                        rounding = c("cell", "total")) {
  level <- match.arg(level, names(weights$groups))
  rounding <- match.arg(rounding)
  group <- weights$groups[[level]]
  if (is.null(groups)) {
    stopifnot(length(proportion) == 1L, is.finite(proportion),
              proportion >= 0, proportion < 1)
    target <- proportion * lengths(group$by_cell)
    counts <- round(target)
    if (rounding == "total") {
      counts <- floor(target)
      extra <- round(sum(target)) - sum(counts)
      if (extra > 0) {
        cells <- sample.int(length(counts), extra, prob = target - counts)
        counts[cells] <- counts[cells] + 1L
      }
    }
    if (any(counts >= lengths(group$by_cell))) {
      stop("The requested proportion would remove all groups in a sampling pool.")
    }
    groups <- unlist(Map(function(pool, count) {
      pool[sample.int(length(pool), count)]
    }, group$by_cell, counts), use.names = FALSE)
  }
  stopifnot(is.numeric(groups), !anyDuplicated(groups),
            all(groups %in% group$eligible))
  dropped <- which(group$indicator_group %in% groups)

  if (level %in% c("topic", "pillar", "topic_pillar")) {
    cell_group <- vctrs::vec_match(select(weights$cells, names(group$keys)), group$keys)
    cell_weights <- as.numeric(!cell_group %in% groups)
    stopifnot(sum(cell_weights) > 0)
    return(list(cell_weights = cell_weights, dropped = dropped, selected = groups))
  }

  kept <- weights$points
  kept[dropped, ] <- 0

  # Give surviving groups their baseline budgets before allocating the weights
  # of empty groups at the next level up.
  subcategory_kept <- rowsum(kept, weights$subcategory, reorder = FALSE)
  subcategory_budget <- weights$subcategory_points * (subcategory_kept > 0)
  category_kept <- rowsum(subcategory_budget, weights$category, reorder = FALSE)
  category_budget <- weights$category_points * (category_kept > 0)
  cell_kept <- rowsum(category_budget, weights$category_cell, reorder = FALSE)
  if (weights$common && any(weights$cell_points > 0 & cell_kept == 0)) {
    stop("Every positive topic–pillar cell needs at least one surviving group.")
  }

  subcategory_scale <- subcategory_budget / (subcategory_kept + (subcategory_kept == 0))
  category_scale <- category_budget / (category_kept + (category_kept == 0))
  cell_scale <- weights$cell_points / (cell_kept + (cell_kept == 0))
  scale <- subcategory_scale *
    category_scale[weights$category, , drop = FALSE] *
    cell_scale[weights$category_cell[weights$category], , drop = FALSE]
  multipliers <- scale[weights$subcategory, , drop = FALSE]
  multipliers[dropped, ] <- 0
  if (weights$common) multipliers <- as.vector(multipliers)
  list(multipliers = multipliers, dropped = dropped, selected = groups)
}
