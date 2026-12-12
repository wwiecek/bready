# Numerical rules in 77_ACMOS.do and 77_Probit_Programs.do.
acmos <- function(values, mode = "and") {
  if (mode == "count") return(rowSums(values, na.rm = TRUE) / ncol(values))
  if (mode == "or") {
    best <- do.call(pmax, c(as.data.frame(values), na.rm = TRUE))
    return(case_when(best == 1 ~ 1, best < .25 ~ 0,
                     between(best, .01, .99) ~ .5))
  }
  case_when(rowSums(values == 0, na.rm = TRUE) > 0 ~ 0,
            rowSums(is.na(values)) > 0 ~ NA_real_,
            rowSums(values >= .01 & values <= .99) > 0 ~ .5,
            TRUE ~ 1)
}

percentile <- function(x, p) {
  if (all(is.na(x))) return(rep(NA_real_, length(p)))
  unname(quantile(x, p, na.rm = TRUE, type = 2))
}

trim_outliers <- function(x) {
  spread <- sd(x, na.rm = TRUE)
  if (is.na(spread)) return(x)
  replace(x, abs(x - mean(x, na.rm = TRUE)) > 3 * spread, NA)
}

linear_score <- function(x, low, high, interior = x) {
  case_when(!is.na(x) & x >= high ~ 100,
            !is.na(x) & x <= low ~ 0,
            TRUE ~ 100 * (interior - low) / (high - low))
}

score_thresholds <- function(x) {
  limits <- percentile(trim_outliers(x), c(.05, .95))
  c(ceiling(limits[1]), floor(limits[2]))
}

probit_score <- function(x, low, high) {
  midpoint <- (high + low) / 2
  floor(100 * pnorm((x - midpoint) / ((low - midpoint) / qnorm(.0049999))) + .5)
}
