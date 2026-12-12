# Rebuild the indicator data, aggregates, validation and standalone review.
Sys.setenv(TZ = "UTC")
for (script in c("prepare", "prepare_inputs", "score", "weight_scores",
                 "link_inputs", "validate")) {
  source(paste0("R/", script, ".R"), local = new.env())
}
rmarkdown::render("review.Rmd", quiet = TRUE, envir = new.env())
