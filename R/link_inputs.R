# Attach original values for the input fields identified by the templates.
# Credit reporting may have more than one source record per economy.
library(tidyverse)

raw <- readRDS("data/raw_inputs.rds")
scored <- readRDS("data/subindicator_scores.rds")
hierarchy <- readRDS("data/hierarchy.rds")

input_columns <- map(raw, names)
listed <- hierarchy |>
  transmute(topic, subindicator_id,
            variable = str_extract_all(source_variables, "[A-Za-z][A-Za-z_0-9]*")) |>
  unnest_longer(variable) |>
  distinct()
fields <- listed |>
  mutate(dataset = map2(subindicator_id, variable, function(id, variable) {
    matches <- names(keep(input_columns, ~ variable %in% .x))
    # Credit indicators use the separate questionnaire-sector data before merging.
    if (str_detect(id, "^(CI_Indic_|FS_CI_)") && "credit" %in% matches) {
      return("credit")
    }
    setdiff(matches, "credit")
  })) |>
  unnest_longer(dataset)

# Additional response fields retain multiple modes or values under skip logic.
mode_fields <- fields |>
  filter(dataset == "expert") |>
  mutate(variable = paste0("v_", variable)) |>
  filter(variable %in% input_columns$expert)
fields <- bind_rows(fields, mode_fields) |> distinct()
stopifnot(n_distinct(fields$subindicator_id) == nrow(hierarchy))

source_values <- imap(raw, function(data, dataset_name) {
  variables <- unique(fields$variable[fields$dataset == dataset_name])
  if (!length(variables)) return(NULL)
  data |>
    select(iso3 = ISOCODE, all_of(variables), any_of("exp_sector")) |>
    mutate(source_row = row_number()) |>
    pivot_longer(all_of(variables), names_to = "variable", values_to = "original_value",
                 values_transform = list(original_value = as.list)) |>
    mutate(dataset = dataset_name)
}) |>
  list_rbind()

linked <- fields |>
  inner_join(source_values, by = c("dataset", "variable"),
             relationship = "many-to-many") |>
  semi_join(scored, by = c("iso3", "subindicator_id")) |>
  arrange(dataset, variable, source_row)
saveRDS(linked, "data/subindicator_inputs.rds")

original <- linked |>
  summarise(data_source = paste(sort(unique(dataset)), collapse = ", "),
            original_values = list(pick(dataset, source_row, exp_sector, variable,
                                        original_value)),
            .by = c(iso3, subindicator_id))
scored <- scored |>
  left_join(original, by = c("iso3", "subindicator_id"), relationship = "one-to-one") |>
  mutate(data_source = coalesce(data_source, "credit (no source record)"))

saveRDS(scored, "data/subindicator_scores.rds")
