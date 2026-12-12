# Rebuild the baseline from the source inputs and render the review pages.
Sys.setenv(TZ = "UTC")
for (script in c("prepare", "prepare_inputs", "score", "weight_scores",
                 "link_inputs")) {
  source(paste0("R/", script, ".R"), local = new.env())
}
source("replication/validate.R", local = new.env())
for (page in c("review", "weights", "weight-wheel")) {
  rmarkdown::render(paste0("replication/", page, ".Rmd"),
                    knit_root_dir = getwd(), quiet = TRUE, envir = new.env())
}
