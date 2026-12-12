# B-READY 2025 indicator sensitivity

The original indicator-only analysis can be regenerated from [review.Rmd](review.Rmd).
The current [sensitivity report](../../sensitivity-report.html) uses the broader group-removal framework.
In the original report, the probability selector changes the central
score and rank intervals and the pairwise ordering threshold. Across 10,000 draws, the mean score SD was 1.00
points, the mean absolute rank change was 2.03 places and the mean ordering
probability was 97.5% across all pairs, 63.2% across adjacent pairs and 85.3%
within the baseline top ten.

## Reproduce

From the RStudio project root, with the baseline replication outputs in
`data/`:

```sh
Rscript sensitivity/indicator-drop/run.R
Rscript -e 'rmarkdown::render("sensitivity/indicator-drop/review.Rmd", knit_root_dir = getwd())'
```

The review uses rmarkdown, Pandoc, ggplot2, scales, patchwork and DT. The
simulation seed is 202512. Outputs are kept under `data/indicator-drop/`:

| File | Contents |
| --- | --- |
| `draws.rds` | Score and rank matrices (draws × economies, columns labelled by ISO3), baseline, seed and removal counts by topic–pillar |
| `summary.rds` | Economy and overall statistics, all pairwise comparison probabilities and summaries by pair group |

[R/simulate_weights.R](../../R/simulate_weights.R) prepares contributions with the
existing scorer and provides a generic overall-score simulator. A generator
receives the prepared data and can supply indicator multipliers, a matrix
of economy-specific multipliers, cell weights, or a combination. The drop
rule, summaries and review live here.

## Decisions and checks

- The draw is uniform without replacement within each cell and shared by
  all economies. It selects `round(0.20 * n)` indicators in a cell. The two
  Dispute Resolution template entries with zero points for every economy
  are outside the sampling pool.
- A dropped indicator loses all its subindicators. Each retained indicator
  keeps its internal split of effective points. The redistribution uses
  these effective points after the official missingness and applicability
  adjustments. Zero-point components stay at zero.
- Within each surviving parent, its budget is allocated to surviving
  children in proportion to their original effective points. An emptied
  subcategory relinquishes its budget within the category, and an emptied
  category does the same within the topic–pillar. This conserves each
  economy’s baseline effective cell budget, which can differ from 100.
  Two Business Insolvency operational-efficiency cells are already at zero
  for Palestine and Samoa. Every initially positive cell has more positive
  indicators than the number removed, so all draws retain recipients.
- The overall score is the replication’s equal-weight average of the 30
  topic–pillar scores. Scores remain unrounded. Exact ties receive average
  ranks, and the top-ten probability is the share of draws with rank at
  most 10. Pair probabilities compare two scores from the same draw.
  Preservation requires the baseline leader to remain strictly ahead.
  Exact baseline ties carry separate ahead, tied and behind probabilities
  and are omitted from the aggregate ordering statistics. There were no
  exact baseline ties in 2025.
- Validation checks baseline reproduction at 0% removal, selection counts,
  common selection and zero points for unavailable entries. It checks
  parent budgets and proportional shares at each level, including draws
  that empty subcategories and categories, and compares against the
  existing leaf-level scorer. A 100-draw pilot runs before the full analysis.
