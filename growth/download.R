# Cache unmodified official downloads and record their provenance.
library(tidyverse)

db <- "https://archive.doingbusiness.org/content/dam/doingBusiness/excel/db-2021/"
wb <- "https://api.worldbank.org/v2/"
ilo <- "https://rplumber.ilo.org/"
db_files <- c("Historical-Data--DB04-DB20-.xlsx",
              "Explanations-for-Historical-Data-Changes.xlsx",
              "DB2021_PT_GNIpc-update.xlsx", "DB2021_TAB_Case-study-update.xlsx")
wdi_codes <- str_split_1(
  paste("NY.GDP.MKTP.KD.ZG NY.GDP.MKTP.KN NY.GDP.MKTP.PP.KD",
        "NY.GDP.PCAP.PP.KD NY.GDP.PCAP.KD.ZG SL.GDP.PCAP.EM.KD",
        "SP.POP.TOTL SP.POP.1564.TO SL.TLF.TOTL.IN SL.UEM.TOTL.ZS",
        "NE.GDI.FTOT.ZS NE.GDI.FPRV.ZS BX.KLT.DINV.WD.GD.ZS",
        "NE.TRD.GNFS.ZS IC.BUS.NDNS.ZS"),
  " "
)
ilo_ids <- c("EMP_TEMP_SEX_AGE_NB_A", "EMP_2EMP_SEX_AGE_NB_A")
ilo_dicts <- c("source", "obs_status", "ref_area", "indicator")
query_end <- as.integer(format(Sys.Date(), "%Y"))
sources <- bind_rows(
  tribble(
    ~file, ~url, ~version,
    "bready/2024-reproducibility.zip",
    "https://reproducibility.worldbank.org/catalog/187/download/537/FR_WLD_2024_155.zip",
    "FR_WLD_2024_155",
    "bready/2024-published.zip",
    paste0("https://datacatalogfiles.worldbank.org/ddh-published/0066291/",
           "DR0094435/B-READY_ALL_DATA_2024.zip"),
    "2024; scored workbook 2024-10-03",
    "bready/2025-reproducibility.zip",
    "https://reproducibility.worldbank.org/catalog/428/download/1223",
    "FR_WLD_2025_523",
    "bready/2025-published.zip",
    paste0("https://www.worldbank.org/content/dam/sites/b-ready/documents/",
           "excel/B-READY_ALL_DATA_2025.zip"),
    "2025; scores 2025-12-10; answers 2025-12-23",
    "pwt/pwt110.xlsx", "https://dataverse.nl/api/access/datafile/554105", "11.0",
    "wdi/economies.json", paste0(wb, "country?format=json&per_page=400"),
    "API v2 economy catalogue"
  ),
  tibble(file = paste0("doing-business/", db_files),
         url = paste0(db, db_files), version = "World Bank archive, DB21 files"),
  tibble(file = str_c("wdi/", wdi_codes, "-data.json"),
         url = str_c(wb, "country/all/indicator/", wdi_codes,
                     "?source=2&date=1990:", query_end,
                     "&format=json&per_page=20000"),
         version = "WDI source 2, API v2"),
  tibble(file = str_c("wdi/", wdi_codes, "-meta.json"),
         url = str_c(wb, "indicator/", wdi_codes, "?source=2&format=json"),
         version = "WDI source 2, API v2 metadata"),
  tibble(file = str_c("ilo/", ilo_ids, ".csv.gz"),
         url = str_c(ilo, "data/indicator?format=.csv.gz&id=", ilo_ids),
         version = c("ILOSTAT bulk, live", "ILO modelled estimates, live")),
  tibble(file = str_c("ilo/", ilo_dicts, "-en.csv"),
         url = str_c(ilo, "metadata/dic?format=.csv&lang=en&var=", ilo_dicts),
         version = "ILOSTAT bulk, live code list")
)

previous <- if (file.exists("data/raw/manifest.csv")) {
  read_csv("data/raw/manifest.csv", col_types = cols(.default = col_character()))
} else tibble()

manifest <- pmap_dfr(sources, function(file, url, version) {
  path <- file.path("data/raw", file)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  if (!file.exists(path)) {
    legacy <- c("bready/2025-reproducibility.zip" = "inputs/b-ready-2025.zip",
                "bready/2025-published.zip" = "inputs/b-ready-2025-published.zip")
    legacy_path <- unname(legacy[file])
    partial <- paste0(path, ".partial")
    if (!is.na(legacy_path) && file.exists(legacy_path)) {
      stopifnot(file.copy(legacy_path, partial, overwrite = TRUE,
                          copy.date = TRUE))
    } else {
      curl::curl_download(url, partial, handle = curl::new_handle(
        connecttimeout = 25, timeout = 240
      ))
    }
    stopifnot(file.info(partial)$size > 0, file.rename(partial, path))
  }

  sha256 <- digest::digest(file = path, algo = "sha256")
  prior <- previous[which(previous$file == file & previous$sha256 == sha256), ]
  if (nrow(prior) == 1) {
    # A cached response keeps its original URL and retrieval date.
    return(select(prior, file, url, version, retrieved, bytes, sha256))
  }
  if (str_detect(file, "^wdi/.*-data[.]json$")) {
    response <- jsonlite::fromJSON(path, simplifyVector = FALSE)
    version <- str_c(version, "; last updated ", response[[1]]$lastupdated)
  }
  tibble(file, url, version, retrieved = as.character(as.Date(file.mtime(path))),
         bytes = as.character(file.info(path)$size), sha256)
})
write_csv(manifest, "data/raw/manifest.csv")
