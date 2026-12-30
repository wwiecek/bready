# B-READY 2025

[Open the B-READY 2025 website](https://wwiecek.github.io/bready/).
The site opens on the sensitivity analysis and includes the replication results,
interactive weight exploration, weight wheel and PCA of economy profiles.

The [replication](replication/README.md) rebuilds the World Bank’s scores for
101 countries. The [sensitivity analysis](sensitivity/group-drop/README.md)
uses those scores to measure how rankings respond to removing components or
varying weights. Source archives and intermediate scores are kept locally
under `inputs/` and `data/`.

## Historical business environment and growth data

The [data guide](growth/README.md) covers B-READY 2024 and 2025, Doing
Business DB2004–DB2020, WDI, Penn World Table and ILOSTAT. The
[coverage report](growth/coverage.html) documents the available years,
methodology changes and matches to growth outcomes. The new workflow stores
source files under `data/raw/` and CSV and RDS tables under `data/processed/`.

## Update the website

Run these commands from the RStudio project root. With the replication scores
and simulation results already in `data/`, regenerate just the reports you
changed. To rebuild everything from the public inputs, run the full sequence:

```sh
bash download.sh
Rscript replication/run.R
Rscript -e 'source("sensitivity/group-drop/run.R"); run_drop_experiments(); run_drop_variants()'
Rscript -e 'source("sensitivity/weight-uncertainty/run.R"); run_weight_uncertainty()'
Rscript -e 'rmarkdown::render("sensitivity/group-drop/review.Rmd", output_file = "sensitivity-report.html", output_dir = getwd(), knit_root_dir = getwd())'
Rscript -e 'rmarkdown::render("website/pca/pca.Rmd", knit_root_dir = getwd())'
```

Preview the static site with Python 3:

```sh
python3 website/build.py
python3 -m http.server 8000 --directory website/_site
```

Open <http://localhost:8000/>. Commit the updated sources, rendered HTML and
`sensitivity/group-drop/robustness.csv` and push to `main`. The
[Pages workflow](.github/workflows/pages.yml) assembles and deploys the
checked-in reports and their static assets. The workflow runs without R or
access to the raw inputs and intermediate outputs. GitHub Pages uses **GitHub
Actions** as the publishing source.

## Reuse the scored indicators

```r
source("R/reweight.R")
scores <- score_with_weights()
```

This returns the baseline scores from indicator through overall rank using the
saved subindicator scores. To change their allocation, pass `pillar_points`
as a numeric vector aligned with the scored rows, or a function that takes
those rows and returns one finite, non-negative point value per row. The
points must be on the topic–pillar scale. For example, a weight of 5 gives
a component worth up to five points in that cell. A missing scored response
contributes zero, with the remaining weights kept as supplied.

The optional `cell_weights` table takes `topic`, `pillar` and `weight` with
one row per topic–pillar cell. These are relative weights. The function
normalises them over each topic, each pillar and over all 30 cells for the
respective averages. Their default is equal weights. Categories, subcategories
and indicators always sum their component contributions.

## Reuse the weight wheel

[The weight wheel](replication/weight-wheel.html) uses the standalone
[Canvas renderer](js/sunburst.js). The chart accepts one record per leaf,
with a non-negative weight in any common unit and an optional score on a
0–100 scale. A path lists the nodes from the inner ring to the leaf.
IDs distinguish siblings and labels can repeat in different branches.
Weights add up from the leaves. The renderer normalises the angles over the
total weight and computes colour scores from the weighted mean of leaves
with scores.

Load `js/sunburst.js` in a page with a square, responsively sized canvas,
then pass in the records. To swap the weights, call `setData()` again
with the new records. The renderer retains the focused branch if its path
still exists.

```js
const wheel = createSunburst({canvas: document.querySelector("canvas")});
wheel.setData([
  {path: [{id: "a", label: "Topic A"}, {id: "p1", label: "Pillar 1"}],
   weight: 25, score: 68},
  {path: [{id: "a", label: "Topic A"}, {id: "p2", label: "Pillar 2"}],
   weight: 25, score: 72},
  {path: [{id: "b", label: "Topic B"}, {id: "p1", label: "Pillar 1"}],
   weight: 50}
]);
wheel.setOptions({color: "score", depth: 2});
```

The optional `onFocus(node, root)` and `onHover(node, event)` callbacks can
drive a branch list or tooltip, as in the B-READY page.
