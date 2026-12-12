## 1. Methodology

We use multiplicative lognormal perturbations as the main specification. They are straightforward to implement and allow us to express uncertainty in terms of relative changes to existing weights.

At every level of the hierarchy, take the original weights of components sharing the same parent, multiply each weight by an independently drawn lognormal random variable, and normalise the resulting weights to sum to one.

This guarantees positive weights that sum to one, preserves structural zero weights, and works equally well with equal and unequal baseline weights. The original relative weights are central on the log-ratio scale, although expected normalised weights need not equal the baseline weights exactly.

We parameterise the distribution using a multiplicative factor rather than directly specifying sigma.

| Uncertainty | Sigma | Middle 95% of weight multipliers before normalisation |
|---|---:|---:|
| None | 0 | 1 |
| Mild | 0.207 | 0.67–1.5 |
| Moderate | 0.354 | 0.5–2 |
| Strong | 0.707 | 0.25–4 |
| Very strong | 1.175 | 0.1–10 |

These values follow from sigma = log(f)/1.96, where f is the upper multiplicative factor.

## 2. Simulation scenarios

| Level | B1: Mild | B2: Moderate | B3: Strong | B4: Hierarchical |
|---|---|---|---|---|
| Topics | Mild | Moderate | Strong | Strong |
| Pillars | Mild | Moderate | Strong | Strong |
| Categories | Mild | Moderate | Strong | Moderate |
| Subcategories | Mild | Moderate | Strong | Moderate |
| Indicators | Mild | Moderate | Strong | Mild |

B4 reflects the intuition that we may be more uncertain about the relative importance of entire policy domains than about the importance of closely related indicators.

The proposed distributions and levels of variation are modelling assumptions, rather than quantities estimated from data. We therefore present the results across a range of assumptions rather than defend any single specification as the correct one.
