# Summarise economy variability and within-draw pairwise ordering.
summarise_simulations <- function(results, baseline) {
  stopifnot(identical(colnames(results$scores), baseline$iso3),
            identical(dimnames(results$scores), dimnames(results$ranks)))
  score_interval <- apply(results$scores, 2, quantile, c(0.025, 0.975))
  rank_interval <- apply(results$ranks, 2, quantile, c(0.05, 0.95))
  rank_change <- sweep(-results$ranks, 2, baseline$rank, "+")
  economies <- baseline |>
    transmute(iso3, economy, baseline_score = score, baseline_rank = rank,
              mean_score = colMeans(results$scores),
              score_sd = apply(results$scores, 2, sd),
              score_low = unname(score_interval[1, ]),
              score_high = unname(score_interval[2, ]),
              mean_rank = colMeans(results$ranks),
              rank_low = unname(rank_interval[1, ]),
              rank_high = unname(rank_interval[2, ]),
              mean_abs_rank_change = colMeans(abs(rank_change)),
              prob_top_ten = colMeans(results$ranks <= 10)) |>
    arrange(baseline_rank, iso3)

  ordered <- order(baseline$rank, baseline$iso3)
  positions <- combn(seq_along(ordered), 2)
  pair <- matrix(ordered[positions], nrow = 2)
  score_gap <- baseline$score[pair[1, ]] - baseline$score[pair[2, ]]
  comparisons <- vapply(seq_along(score_gap), function(i) {
    difference <- results$scores[, pair[1, i]] - results$scores[, pair[2, i]]
    c(ahead = mean(difference > 0), tied = mean(difference == 0),
      behind = mean(difference < 0))
  }, numeric(3))
  pairs <- tibble(higher = baseline$iso3[pair[1, ]],
                  lower = baseline$iso3[pair[2, ]],
                  score_gap = score_gap,
                  adjacent = positions[2, ] - positions[1, ] == 1L)
  # Adjacency and top-ten membership use the sorted baseline order and ranks.
  pairs <- pairs |>
    mutate(top_ten = baseline$rank[pair[2, ]] <= 10,
           prob_preserved = if_else(score_gap > 0, comparisons["ahead", ], NA_real_),
           prob_tied = comparisons["tied", ],
           prob_higher_ahead = comparisons["ahead", ],
           prob_lower_ahead = comparisons["behind", ])

  comparable <- filter(pairs, score_gap > 0)
  pair_groups <- bind_rows(
    mutate(comparable, group = "All pairs"),
    mutate(filter(comparable, adjacent), group = "Adjacent pairs"),
    mutate(filter(comparable, top_ten), group = "Within baseline top ten")
  ) |>
    summarise(n_pairs = n(), mean_preserved = mean(prob_preserved),
              above_60 = mean(prob_preserved > 0.60),
              above_80 = mean(prob_preserved > 0.80),
              above_90 = mean(prob_preserved > 0.90),
              above_95 = mean(prob_preserved > 0.95), .by = group)
  overall <- economies |>
    summarise(mean_score_sd = mean(score_sd),
              mean_score_interval_width = mean(score_high - score_low),
              mean_abs_rank_change = mean(mean_abs_rank_change),
              mean_rank_interval_width = mean(rank_high - rank_low))
  list(economies = economies, overall = overall, pairs = pairs,
       pair_groups = pair_groups)
}
