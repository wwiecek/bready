# Shared paths and checks for the acquisition and preparation scripts.

economy_id <- function(code) {
  # Keep Kosovo's World Bank code as a documented non-ISO exception.
  code[code %in% c("KSV", "XKO", "KOS")] <- "XKX"
  code <- dplyr::recode(code, ROM = "ROU", TMP = "TLS", WBG = "PSE", ZAR = "COD")
  code[!code %in% c(ISOcodes::ISO_3166_1$Alpha_3, "XKX")] <- NA_character_
  code
}

save_table <- function(data, path) {
  path <- file.path("data/processed", path)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  readr::write_csv(data, paste0(path, ".csv"), na = "")
  saveRDS(data, paste0(path, ".rds"))
}

check_key <- function(data, ...) {
  key <- dplyr::select(data, ...)
  stopifnot(!anyNA(key), !anyDuplicated(key))
}
