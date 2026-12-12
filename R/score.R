# Apply the official topic rules to prepare economy-level subindicator scores.
library(tidyverse)
source("R/scoring_rules.R")
source("R/run_rules.R")

hierarchy <- readRDS("data/hierarchy.rds")
inputs <- readRDS("data/scoring_inputs.rds")
auxiliary <- readRDS("data/raw_inputs.rds")
code_dir <- "inputs/package/FR_WLD_2025_523/Reproducibility package/03_Code"
topic_files <- Sys.glob(file.path(code_dir, "06_Special_Score/*mode_special_sub.do"))
topic_codes <- str_match(basename(topic_files), "^\\d+([A-Z]+)_")[, 2]

results <- map2(topic_files, topic_codes, function(file, code) {
  message("Scoring ", code)
  tryCatch({
    output <- run_rules(inputs, file, code_dir, auxiliary)
    if (code == "IT") {
      trade_ids <- hierarchy$indicator_id[hierarchy$topic == code]
      names(output)[match(intersect(trade_ids, names(output)), names(output))] <-
        paste0(intersect(trade_ids, names(output)), "a")
    }
    ids <- hierarchy$subindicator_id[hierarchy$topic == code]
    absent <- setdiff(ids, names(output))
    if (length(absent)) message("  Absent: ", paste(absent, collapse = ", "))
    scored <- output |>
      select(iso3 = ISOCODE, any_of(ids)) |>
      pivot_longer(-iso3, names_to = "subindicator_id", values_to = "score")
    list(scores = scored, absent = absent, error = NULL)
  }, error = function(e) {
    message(conditionMessage(e))
    list(scores = NULL, absent = hierarchy$subindicator_id[hierarchy$topic == code],
         error = conditionMessage(e))
  })
}) |>
  set_names(topic_codes)
saveRDS(results, "data/topic_scoring.rds")
