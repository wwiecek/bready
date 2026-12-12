# Hierarchical uncertainty about weights

The [sensitivity report](../../sensitivity-report.html) includes B1–B4 alongside
the removal experiments. The [methodology](methodology.md) gives the
specification and both scenario tables.

Run from the RStudio project root after generating the replication scores:

```sh
Rscript -e 'source("sensitivity/weight-uncertainty/run.R"); run_weight_uncertainty()'
```

The runner uses 10,000 draws per scenario and a separate reproducible seed for
each. Each draw starts from the nominal hierarchy. Topics have equal baseline
weights, as do the pillars within each topic. The draw gives each topic its own
distribution of pillar weights. Categories, subcategories and indicators use
nominal points to determine their local baseline shares.

The product of the local weights gives each indicator's overall share.
Changes to the nominal shares are applied as common factors to the saved
scored contributions, preserving the replication's country-specific treatment
of missing and inapplicable indicators and the allocation within indicators.
The runner checks the baseline with zero perturbation, the sums of the local
and overall weights, and structural zeros.

Outputs are in `data/weight-uncertainty/`. Each `B*.rds` contains the score
and rank matrices, baseline, seed, sigma and robustness summaries. Each
`B*-weights.rds` contains the 10,000 realised local weights at all five levels,
with draws in rows. For each level, `keys` identifies the components in column
order, `parent` points to the corresponding row of the preceding level and
`baseline` gives the original local shares. Topic weights share one parent.
The saved local weights and parent indices also recover the overall weights.

To regenerate the HTML, follow the [report commands](../group-drop/README.md).
