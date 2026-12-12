# Repository Guidelines

## Project structure

This repository reproduces the World Bank’s B-READY 2025 scores for 101
economies. The scripts in `R/` prepare inputs, apply the scoring rules,
aggregate results and recalculate scores with alternative weights. The
`replication/` directory contains the pipeline entry point, validation
script, R Markdown reports and rendered HTML. The reusable Canvas renderer
lives in `js/sunburst.js`. Keep downloaded archives in `inputs/` and generated
RDS files in `data/`. Both directories are ignored by Git.

## Build and run

Run commands from the RStudio project root. Install R, Pandoc, Bash, curl and
unzip, plus the R packages listed in [the replication guide](replication/README.md).

- `bash download.sh` downloads and extracts the two World Bank archives.
- `Rscript replication/run.R` rebuilds the baseline, runs validation and
  renders the review, weights and sunburst reports.

Edit reports in their `.Rmd` sources and regenerate the corresponding HTML.

## Coding style

Use two-space indentation, descriptive `snake_case` names and `<-` for
assignment in R. Use project-relative paths and prefer tidyverse pipelines for
data manipulation. Keep analysis scripts linear, with package imports and
local `source()` calls near the top. Keep reusable helpers in `R/` and give
each analysis script a clear output or workflow stage.

## Validation

The replication uses assertions in `replication/validate.R`. Run
`Rscript replication/validate.R` on its own once the required RDS files exist.
For changes to scoring or aggregation, run the full pipeline and check that
published scores still agree within `1e-8` points. For changes to interactive
reports, open the regenerated HTML in a browser and exercise the affected
controls.

## Commits and pull requests

Use short, imperative commit subjects, as in “Initialise B-READY 2025 R
replication”. In a pull request, describe the change, list the checks run and
explain any effect on scores or ranks. Link the relevant issue if there is one,
and include screenshots for visible changes to the reports.
