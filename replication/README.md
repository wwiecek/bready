# B-READY 2025 replication in R

This project scores the 2025 release from its economy-level expert responses,
Enterprise Survey measures and supplementary inputs. It reproduces the
published indicator, subcategory, category, topic–pillar, topic and pillar
scores for all 101 economies. The overall score is the equal-weight average
of the 30 topic–pillar scores.

Open [review.html](review.html) for the summary, validation, distributions
and searchable economy tables. Open [weights.html](weights.html) for the
interactive weight hierarchy and economy comparisons, or [sunburst.html](sunburst.html)
for the circular view.

## Reproduce

Run from the RStudio project root with R, Pandoc, Bash, curl and unzip
available. The R packages are tidyverse, haven, readxl, rmarkdown, knitr and
DT. The verified run used R 4.3.3, dplyr 1.2.0, haven 2.5.5, readxl 1.4.5 and
ggplot2 4.0.2.

```sh
bash download.sh
Rscript replication/run.R
```

The downloader retains both original archives in `inputs/` and resumes
incomplete downloads. The April 2026 [reproducibility package](
https://reproducibility.worldbank.org/index.php/catalog/428/related-materials)
has SHA-256
`2c2d8d0e4f72f486d88a1938b9502882af8ff90ca0191ecdbd7fb089188cb022`.
The December 2025 [published data archive](
https://www.worldbank.org/content/dam/sites/b-ready/documents/excel/B-READY_ALL_DATA_2025.zip)
has SHA-256
`59a8a83b5d91faf7f8d0ecd979b49ab44477b8db3b5f4849e93ca1217a95d109`.
The archives and generated RDS files stay local.

`R/prepare.R` reads the combined template distributed by the Bank and the
published score workbook. `R/prepare_inputs.R` reads the inputs and scores
the WBES measures. `R/score.R` applies the packaged topic rules in R using
the limited command evaluator in `R/run_rules.R`. It requires the packaged
rule files. `R/weight_scores.R` applies the official point adjustments.
`R/aggregate.R` then sums contributions through the hierarchy. A Stata
installation is unnecessary.

## Saved data

| RDS file in `data/` | Contents |
| --- | --- |
| `hierarchy.rds` | 1,272 template rows with stable indicator IDs, nominal weights, inputs and rule descriptions |
| `raw_inputs.rds`, `scoring_inputs.rds` | Imported source tables and the merged inputs to the topic rules |
| `topic_scoring.rds` | Per-topic unweighted scores in the units returned by the official scoring rules |
| `subindicator_scores.rds` | 128,472 economy–subindicator rows with scores, original input values, nominal and economy-specific weights, and point contributions |
| `subindicator_inputs.rds` | Template-linked inputs keyed by economy, component, dataset, source row and source variable |
| `raw_scores.rds` | Scores from the raw inputs at every aggregation level, including overall ranks |
| `published.rds`, `indicator_crosswalk.rds` | Official benchmarks and the mapping from workbook headings to indicator IDs |
| `raw_score_checks.rds` | Row-level comparison of the R results against the published figures |
| `published_indicators.rds`, `aggregate_scores.rds`, `aggregation_checks.rds` | Independent aggregation check starting from the published indicator contributions |

In `subindicator_scores.rds`, `score` is the scored fraction used in
aggregation. `pillar_points` gives the nominal maximum contribution.
`adjusted_pillar_points` incorporates the official adjustments, and
`effective_pillar_points` is the weight carried into the sum after applying
missingness. `effective_overall_weight` is effective pillar points divided
by 3,000, so a component’s contribution to the overall 0–100 score is
`100 * score * effective_overall_weight`. Zero effective points can also
denote an inapplicable measure or a template component that contributes to
another rule. The nested original values retain all matching credit-sector
records for the fields named in the template. The complete imported source
tables also retain other fields used by the Stata rules.

The shared [reweighting function](../R/reweight.R) reads the saved scores and
recalculates aggregates with supplied weights. See the [project README](../README.md)
for its inputs.

## Validation

All available published levels agree within `1e-8` points. The public workbook
provides indicator totals, so components within an indicator can be checked
through their combined contribution. Two Dispute Resolution template entries
have no independent weight. There are no unresolved score discrepancies at
the published levels. The sourced rules and inputs derive from the World Bank
package under its [BSD 3-Clause licence](../LICENSE-world-bank.txt).
