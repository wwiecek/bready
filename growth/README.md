# Business environment and economic growth data

The [coverage report](coverage.html) documents availability, reference dates,
methodology changes and matched forward growth. The [source manifest](source-manifest.csv)
records the local snapshot's URLs, versions, retrieval dates, sizes and SHA-256
hashes. Data files are stored locally and ignored by Git.

## Rebuild from the project root

Use R with `tidyverse`, `readxl`, `haven`, `ISOcodes`, `jsonlite`, `curl`,
`digest` and `knitr`, plus Quarto for the report.

```sh
Rscript growth/download.R
Rscript growth/prepare_business.R
Rscript growth/prepare_macro.R
Rscript growth/audit_coverage.R
quarto render growth/coverage.qmd
```

The downloader reuses each cached file and writes `data/raw/manifest.csv`.
To refresh a live series, archive its existing snapshot and remove the
corresponding cached source files before rerunning the download. For identical
inputs, use the files matching the checked-in manifest. The World Bank and ILO
APIs can revise their historical values. The downloader reuses the existing
2025 ZIP files in `inputs/` when available.

## Find the data

The existing replication uses `inputs/`, root-level RDS files under
`data/`, and the existing sensitivity analysis directories there. The
growth workflow adds `data/raw/` and `data/processed/`.

| Path under `data/processed/` | Contents and keys |
|---|---|
| `doing-business/corrected`, `doing-business/db20_vintage` | The two historical sheets. One row per source code, edition and source column. City codes are retained with `geography = "city"`. The values include original strings and a numeric field. `No Practice` is recorded as a status. |
| `bready/scores` | One row per edition, source code, worksheet and source column. The score dictionaries retain the original headers and parent labels. `derived_overall_score` is our equally weighted mean of the three published pillars. Underlying point contributions are on the workbook scales. |
| `bready/answers` | Published economy responses with source question codes and text. The 2024 ZIP includes economy responses for the four non-scored economies. The 2025 ZIP includes answers for the 101 scored economies. |
| `bready/wbes-2024`, `bready/wbes-2025` | Economy-level Enterprise Survey indicators supplied in the reproducibility packages, with original Stata variables and labels in the dictionary. The 2025 source specifies the survey year in `country`, and includes one economy without a published 2025 score. The 2024 survey year is unset in this extract. |
| `macro/wdi` | WDI API results for all 15 requested series, including the supplied regional aggregates. Keys are economy/source code, variable and calendar year. |
| `macro/pwt` | Full PWT 11.0 main table, including 1950–1989. Original column names and publisher flags are retained. |
| `macro/ilostat` | Annual employment age 15+, both sexes, from national series and the ILO modelled release. Keys are reference area, underlying source, indicator and calendar year. The original country/area, survey, status and note codes are retained. The processed modelled-release rows can include projections. |
| `macro/levels`, `macro/growth` | Source-specific outcomes. Join on economy, year and the relevant outcome and source. For ILOSTAT, preserve the underlying survey source and series break identifier. Growth also has direction and horizon. |
| `dictionary/` | Original indicator names, units or descriptions and formulas. For B-READY responses, the technical variable and full question text are stored with the answers. |
| `coverage/` | Topic and pillar coverage, macro coverage by year, economy code crosswalk, matching counts, consecutive-year counts and individual overlap checks. |

Every table is written as CSV and RDS. The raw Doing Business workbook also
contains revision and explanation sheets. The raw B-READY replication packages
retain expert inputs at their original granularity, scoring templates and
methodology notes.

`economy_id` contains ISO 3166-1 alpha-3 codes where available, with `XKX` as
the shared Kosovo code. Source aliases include `ROM` to `ROU`, `TMP` to
`TLS`, `WBG` to `PSE`, and `ZAR` to `COD`. The unmatched WDI Channel
Islands aggregate of territories and historical ILO Netherlands Antilles code
are kept in their source tables, with no harmonised code. The crosswalk
records these exceptions and the geographical units excluded from matching.

Growth is `100 * (log(end_level) - log(start_level)) / horizon`, using
positive levels at the exact endpoints. `year` is the first endpoint for
forward growth and the last endpoint for backward growth. A missing endpoint
produces no row. WDI's reported annual percentage changes are also retained
in the WDI table. National ILOSTAT growth uses the same underlying series
across endpoints and stays within a block delimited by flagged breaks. It
excludes values flagged as extrapolated, unreliable or imputed. Growth uses
no rows from the ILO modelled release. Provider definitions and reference
periods determine the interpretation of each available outcome.
