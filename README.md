# B-READY 2025

The [replication](replication/README.md) rebuilds the World Bank’s scores for
101 economies from the economy-level inputs. The
[replication review](replication/review.html) includes the validation,
distributions and overall ranking. The [weights guide](replication/weights.html)
shows how points are allocated and how the allocation varies by economy.
The [sensitivity report](sensitivity-report.html) shows how scores and rankings
respond to removing components or varying weights across the hierarchy.

The source archives in `inputs/`, intermediate scores in `data/` and shared R
code in `R/` are available to subsequent analyses. Run all commands from the
RStudio project root.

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

## Reuse the sunburst chart

[The weight wheel](replication/sunburst.html) uses the standalone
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
