# B-READY 2025 group-removal experiments

Open the [sensitivity report](../../sensitivity-report.html) to compare the eight
removal experiments and [four weight uncertainty scenarios](../weight-uncertainty/README.md).
A0 and A1 offer four target removal rates. A2 offers 20%, 30% and 40%.
A0–A2 and B1–B4 offer five central intervals. A3–A4 show the largest fall and
rise across topic omissions, and A6–A7 do the same for omissions of topic-pillar
pairs. The second chart shows three central rank intervals for the baseline top
20, or the resulting ranks for each single-pillar omission.

The table, CSV and chart statistics take the median and maximum absolute
rank change across all 101 countries in each draw or scenario, then average
the two measures separately. For A5, each pillar uses its single scenario.
The two summary tables share a [CSV](robustness.csv) with one row per
experiment and removal setting. The score gap in the CSV is the largest
baseline gap among pairs whose ordering was preserved in at most 95% of
draws or scenarios. The HTML rounds that cutoff up to two decimal places.

From the RStudio project root, using the saved replication scores:

```sh
Rscript -e 'source("sensitivity/group-drop/run.R"); run_drop_experiments()'
```

Generate the 10%, 30% and 40% variants for A0 and A1, and 30% and 40% for A2:

```sh
Rscript -e 'source("sensitivity/group-drop/run.R"); run_drop_variants()'
```

After generating the removal and weight uncertainty draws, regenerate the
standalone review:

```sh
Rscript -e 'rmarkdown::render("sensitivity/group-drop/review.Rmd", output_file = "sensitivity-report.html", output_dir = getwd(), knit_root_dir = getwd())'
```

| Experiment | Removal | Draws |
| --- | --- | ---: |
| A0 | 20% of indicators within each topic–pillar | 10,000 |
| A1 | 20% of subcategories within each topic–pillar | 10,000 |
| A2 | 20% of categories within each topic–pillar | 10,000 |
| A3 | One topic across all pillars | 10 |
| A4 | Two topics across all pillars | 45 |
| A5 | One pillar across all topics | 3 |
| A6 | One topic-pillar pair | 30 |
| A7 | Two distinct topic-pillar pairs | 435 |

A0–A2 sample without replacement using the nearest whole number of positive-point
groups in each topic–pillar for the original 20% runs. The additional variants
round the total number of groups removed across the 30 cells. Each cell removes
either the floor or ceiling of its target count. The extra removals are allocated
to distinct cells at random, with probabilities proportional to the fractional
remainders. A3–A7 enumerate all combinations. A7 includes
topic-pillar pairs that share a topic or pillar.

The same selections and nominal weight changes apply to every country.
The nominal points come from the scoring template, using flexibility plus
benefits points for International Trade as in the replication. Within each
topic–pillar, removed points pass to surviving siblings in proportion to
their original nominal points, moving up a level if a parent is emptied.
The changes scale the original scored contributions, which retain the
replication's country-specific missingness and applicability adjustments.
For A3–A7, the overall score gives equal weight to the remaining topic–pillar
cells.

A0 uses the original seed and draws the same indicator selections as the
earlier [indicator analysis](../indicator-drop/README.md). The new A0 uses
common nominal weight changes, so its scores can differ from that analysis,
which redistributed effective weights separately by country.

`data/group-drop/` receives one RDS file per experiment, with baseline scores,
draw-by-country scores and ranks, the selected group IDs and their lookup,
and the score, rank and pairwise summaries. The `selection` table records
the fraction of eligible indicators removed and their fraction of the
original nominal points across all 30 cells, before redistribution.
For A0–A2, `cell_counts` records the exact group counts by cell. Each
enumerated scenario is labelled by the omitted topic, pillar or topic-pillar pairs.
`overview.csv` gives the mean, minimum and maximum removal fractions and
overall sensitivity measures for each experiment. The additional variants
write the same outputs under `data/group-drop/variants/`. Their `cell_counts`
records the minimum and maximum removals per cell. Fractions are on a 0–1 scale.
