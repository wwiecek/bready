# Transcribe the archived Doing Business and published B-READY workbooks.
library(tidyverse)
library(readxl)
library(haven)
source("growth/common.R")

# Doing Business -----
historical <- "data/raw/doing-business/Historical-Data--DB04-DB20-.xlsx"
db <- map(c("DB21 Data", "DB20 Data"), function(sheet) {
  work <- read_excel(historical, sheet, skip = 3, col_names = FALSE,
                     col_types = "text", .name_repair = "minimal")
  series <- tibble(column = seq_along(work),
                   topic = unlist(work[1, ], use.names = FALSE),
                   original_name = unlist(work[2, ], use.names = FALSE)) |>
    fill(topic) |>
    filter(column > 5, !is.na(original_name)) |>
    mutate(topic = replace_na(topic, "Overall"),
           variable = str_c("column_", column),
           level = case_when(
             topic == "Overall" ~ "overall_score",
             str_starts(original_name, "Score-") &
               !str_detect(original_name, "Postfiling index") ~ "topic_score",
             TRUE ~ "indicator"
           ),
           methodology = str_match(original_name, "[(]([^()]+ methodology)[)]")[, 2],
           units = if_else(level == "indicator",
                           str_match(original_name, "[(]([^()]+)[)]")[, 2],
                           "0–100 points"),
           worksheet = sheet)
  names(work) <- c("source_code", "economy", "region", "income_group",
                   "edition", str_c("column_", seq.int(6L, ncol(work))))
  work <- slice(work, -(1:2)) |>
    mutate(edition = suppressWarnings(as.integer(edition))) |>
    filter(between(edition, 2004L, 2020L), !is.na(source_code)) |>
    mutate(economy_id = economy_id(source_code),
           geography = if_else(str_detect(source_code, "_"), "city", "economy"),
           reference_year = edition - 1L,
           reference_date = as.Date(str_c(reference_year,
                                          if_else(edition >= 2019L,
                                                  "-05-01", "-06-01"))),
           publication_year = if_else(edition == 2004L, 2003L, edition - 1L))
  check_key(work, source_code, edition)
  stopifnot(setequal(work$edition, 2004:2020))
  values <- work |>
    select(source_code, economy, region, income_group, edition, economy_id,
           geography, reference_year, reference_date, publication_year,
           all_of(series$variable)) |>
    pivot_longer(all_of(series$variable), names_to = "variable",
                 values_to = "source_value", values_drop_na = TRUE) |>
    left_join(select(series, variable, topic, level), by = "variable") |>
    mutate(value = suppressWarnings(as.double(source_value)),
           status = if_else(is.na(value), source_value, NA_character_),
           # The tax case study covers the preceding calendar year.
           reference_year = if_else(topic == "Paying taxes",
                                    reference_year - 1L, reference_year),
           reference_date = if_else(topic == "Paying taxes",
                                    as.Date(NA), reference_date))
  stopifnot(all(na.omit(values$status) == "No Practice"))
  list(values = values, dictionary = series)
}) |> set_names(c("corrected", "db20_vintage"))

for (release in names(db)) {
  save_table(db[[release]]$values, str_c("doing-business/", release))
  save_table(db[[release]]$dictionary, str_c("dictionary/doing-business-", release))
}

# B-READY -----
br_dates <- as.Date(c("2023-05-01", "2024-09-01"))
br <- map2(2024:2025, br_dates, function(edition, reference_date) {
  archive <- str_c("data/raw/bready/", edition, "-published.zip")
  files <- unzip(archive, list = TRUE)$Name
  workbook <- unzip(archive, files[str_detect(files, "PILLAR-TOPIC-SCORES.*xlsx$")],
                    exdir = tempdir())
  extracts <- map(excel_sheets(workbook)[-1], function(sheet) {
    pillar_sheet <- str_starts(sheet, "00_")
    header_row <- if (pillar_sheet) 1L else 4L
    work <- read_excel(workbook, sheet, col_names = FALSE,
                       col_types = "text", .name_repair = "minimal")
    # In 2024 the hierarchy is recorded in merged cells. Fill each parent
    # only within its own branch.
    measures <- tibble(column = seq.int(3L, ncol(work)),
                       original_name = unlist(work[header_row, -c(1, 2)]),
                       variable = str_c("column_", column))
    if (!pillar_sheet) {
      measures <- measures |>
        mutate(pillar_label = unlist(work[1, -c(1, 2)]),
               category = unlist(work[2, -c(1, 2)]),
               subcategory = unlist(work[3, -c(1, 2)])) |>
        fill(pillar_label) |>
        group_by(pillar_label) |>
        fill(category) |>
        group_by(pillar_label, category) |>
        fill(subcategory) |>
        ungroup()
    } else {
      measures <- mutate(measures, pillar_label = original_name,
                         category = NA_character_, subcategory = NA_character_)
    }
    measures <- measures |>
      mutate(pillar = str_match(pillar_label, "^Pillar ([123]|III|II|I)")[, 2],
             pillar = recode(pillar, I = "1", II = "2", III = "3"),
             level = case_when(
               pillar_sheet ~ "pillar_score",
               column == 3L ~ "topic_score",
               str_detect(original_name, "^Pillar .*Overall$") ~ "topic_pillar_score",
               str_detect(original_name, "^Category .*Overall$") ~ "category",
               str_detect(original_name, regex("^Sub-?category .*Overall$", ignore_case = TRUE)) ~ "subcategory",
               TRUE ~ "indicator"
             ),
             category = if_else(level %in% c("category", "subcategory", "indicator"),
                                category, NA_character_),
             subcategory = if_else(level %in% c("subcategory", "indicator"),
                                   subcategory, NA_character_),
             worksheet = sheet,
             topic = if (pillar_sheet) NA_character_ else
               str_replace_all(str_remove(sheet, "^.._"), "_", " "),
             units = if_else(str_ends(level, "_score"), "0–100 points",
                             "published score points"),
             edition = edition)
    names(work) <- c("economy", "source_code", measures$variable)
    scores <- slice(work, -seq_len(header_row)) |>
      filter(str_detect(source_code, "^[A-Z]{3}$")) |>
      mutate(economy_id = economy_id(source_code)) |>
      pivot_longer(all_of(measures$variable), names_to = "variable",
                   values_to = "source_value") |>
      left_join(select(measures, variable, worksheet, topic, pillar, level),
                by = "variable") |>
      mutate(value = suppressWarnings(as.double(source_value)),
             status = if_else(is.na(value), source_value, NA_character_),
             edition = edition, publication_year = edition,
             expert_reference_date = reference_date,
             reference_year = as.integer(format(reference_date, "%Y")))
    check_key(scores, source_code, variable)
    list(scores = scores, dictionary = measures)
  })
  scores <- map_dfr(extracts, "scores")
  dictionary <- map_dfr(extracts, "dictionary")
  check_key(scores, source_code, worksheet, variable)
  stopifnot(n_distinct(scores$source_code) == c(`2024` = 50, `2025` = 101)[
    as.character(edition)], all(is.finite(na.omit(scores$value))))
  overall <- scores |>
    filter(level == "pillar_score") |>
    summarise(value = mean(value),
              .by = c(economy, source_code, economy_id, edition, publication_year,
                      expert_reference_date, reference_year)) |>
    mutate(worksheet = "derived", variable = "overall_mean",
           level = "derived_overall_score")
  dictionary <- add_row(dictionary, edition = edition, worksheet = "derived",
                        variable = "overall_mean", level = "derived_overall_score",
                        original_name = "Equal-weight mean of three published pillars",
                        units = "0–100 points")

  # Published answers retain the original question text and response strings.
  answer_files <- files[str_detect(files, "EconomyAnswer|/[^/]+_2024[.]xlsx$")]
  answers <- map_dfr(unzip(archive, answer_files, exdir = tempdir()), function(path) {
    map_dfr(setdiff(excel_sheets(path), "README"), function(sheet) {
      read_excel(path, sheet, col_types = "text") |>
        select(any_of(c("Economy", "Technical Variable Name", "Survey Question Text",
                        "Economy Response", "Data Source"))) |>
        mutate(edition = edition, worksheet = sheet, workbook = basename(path))
    })
  })
  codes <- distinct(scores, economy, economy_id) |>
    add_row(economy = c("Angola", "Israel", "Jamaica", "Jordan"),
            economy_id = c("AGO", "ISR", "JAM", "JOR")) |>
    distinct()
  answers <- left_join(answers, codes, by = c("Economy" = "economy"),
                       relationship = "many-to-one")
  stopifnot(!anyNA(answers$economy_id))
  list(scores = bind_rows(scores, overall), dictionary = dictionary,
       answers = answers)
})
scores <- map_dfr(br, "scores")
save_table(scores, "bready/scores")
save_table(map_dfr(br, "dictionary"), "dictionary/bready-scores")
save_table(map_dfr(br, "answers"), "bready/answers")

# Raw economy-level Enterprise Survey inputs named in the replication packages.
name_key <- function(name) {
  str_remove_all(str_to_lower(stringi::stri_trans_general(name, "Latin-ASCII")),
                 "[^a-z0-9]")
}
wbes <- map(2024:2025, function(edition) {
  archive <- str_c("data/raw/bready/", edition, "-reproducibility.zip")
  member <- unzip(archive, list = TRUE)$Name |>
    str_subset("/01_Raw/.*Indicators_economy-level_.*[.]dta$")
  stopifnot(length(member) == 1L)
  raw <- read_dta(unzip(archive, member, exdir = tempdir()))
  dictionary <- tibble(edition, variable = names(raw), member,
                       definition = map_chr(raw, function(column) {
                         label <- attr(column, "label")
                         if (is.null(label)) NA_character_ else label
                       }))
  codes <- scores |>
    filter(.data$edition == .env$edition) |>
    distinct(economy, economy_id) |>
    transmute(name_key = name_key(economy), economy_id) |>
    add_row(name_key = c("jamaica", "congo", "drc", "gambia", "iraq",
                         "korearepublic"),
            economy_id = c("JAM", "COG", "COD", "GMB", "IRQ", "KOR")) |>
    distinct()
  if (edition == 2024L) {
    raw <- mutate(raw, source_economy = as.character(as_factor(a1)),
                  a1 = as.double(a1), survey_year = NA_integer_)
  } else {
    raw <- mutate(raw, source_economy = str_remove(country, "[0-9]{4}$"),
                  survey_year = as.integer(str_extract(country, "[0-9]{4}$")))
  }
  data <- raw |>
    mutate(edition = .env$edition, name_key = name_key(source_economy)) |>
    left_join(codes, by = "name_key", relationship = "many-to-one") |>
    select(economy_id, edition, survey_year, source_economy, everything(),
           -name_key)
  stopifnot(!anyNA(data$economy_id))
  save_table(data, str_c("bready/wbes-", edition))
  dictionary
})
save_table(bind_rows(wbes), "dictionary/bready-wbes")
