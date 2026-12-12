# Evaluate the subset of Stata commands used by the topic scoring rules.
# Unsupported commands fail with the original source line.
run_rules <- function(data, file, code_dir, auxiliary) {
  values <- list2env(as.list(data))
  saved <- new.env(parent = emptyenv())
  preserved <- NULL
  macros <- new.env(parent = emptyenv())
  macros[["c(alpha)"]] <- paste(letters, collapse = " ")
  macros[["dofile"]] <- code_dir
  macros[["output_data"]] <- "prepared"
  macros[["data_other"]] <- file.path(dirname(code_dir), "01_Raw/03_Topic_Data")
  macros[["do_acmos"]] <- file.path(code_dir, "05_ACMOS")

  get_lines <- function(path) {
    read_file(path) |>
      str_remove_all("(?s)/\\*.*?\\*/") |>
      str_replace_all("///[^\\n]*\\n", " ") |>
      str_split_1("\\r?\\n") |>
      str_remove("//.*$") |>
      str_squish() |>
      discard(~ .x == "" || startsWith(.x, "*"))
  }
  words <- function(x) str_split_1(str_trim(x), "\\s+")
  varlist <- function(x) {
    unlist(map(words(x), function(pattern) {
      if (str_detect(pattern, "[*?]")) return(ls(values, pattern = glob2rx(pattern)))
      if (exists(pattern, values, inherits = FALSE)) return(pattern)
      matches <- ls(values, pattern = paste0("^", pattern))
      if (length(matches) == 1L) return(matches)
      stop("Unresolved variable ", pattern)
    }))
  }
  compare <- function(a, b, op) {
    stata_order <- function(x) {
      if (is.character(x)) return(replace(x, is.na(x), ""))
      tags <- match(haven::na_tag(as.double(x)), letters, nomatch = 0L)
      x[is.na(x)] <- (1 + tags[is.na(x)]) * 1e300
      x
    }
    a <- stata_order(a)
    b <- stata_order(b)
    op(a, b)
  }
  missing_value <- function(x) is.na(x) | (is.character(x) & x == "")
  eval_env <- list2env(list(
    missing = missing_value, mi = missing_value, ceil = ceiling, inrange = dplyr::between,
    inlist = function(x, ...) x %in% c(...),
    cond = ifelse, real = function(x) suppressWarnings(as.numeric(x)), normal = pnorm, invnormal = qnorm,
    round = function(x, unit = 1) sign(x) * floor(abs(x) / unit + .5) * unit,
    stata_na = NA_real_
  ), parent = values)
  for (tag in letters) eval_env[[paste0(".", tag)]] <- haven::tagged_na(tag)
  for (op in c("==", "!=", "<", ">", "<=", ">=")) {
    eval_env[[op]] <- local({
      fn <- get(op, baseenv())
      function(a, b) compare(a, b, fn)
    })
  }
  evaluate <- function(x) {
    x <- str_replace_all(x, "!=", " != ")
    x <- str_replace_all(x, "~=", " != ")
    x <- str_replace_all(x, '"[^"]*"|(?<![[:alnum:]_.])\\.(?![[:alnum:]_.])',
                         function(token) if_else(token == ".", "stata_na", token))
    result <- eval(parse(text = x), eval_env)
    if (is.numeric(result)) result[is.infinite(result) | is.nan(result) & !haven::is_tagged_na(result)] <- NA_real_
    result
  }
  expand <- function(x) {
    tokens <- str_extract_all(x, "`[^`']+'|\\$\\{[^}]+\\}")[[1]]
    for (token in tokens) {
      key <- if (startsWith(token, "$")) substr(token, 3, nchar(token) - 1L) else
        substr(token, 2, nchar(token) - 1L)
      val <- macros[[key]]
      if (is.null(val)) stop("Unresolved macro ", token)
      x <- str_replace_all(x, fixed(token), function(matches) rep(as.character(val), length(matches)))
    }
    while (str_detect(x, "`=[^`']+'")) {
      x <- str_replace_all(x, "`=[^`']+'", function(token) {
        as.character(evaluate(str_sub(token, 3, -2)))
      })
    }
    x
  }
  n <- nrow(data)
  get_data <- function() as_tibble(as.list(values))
  load_data <- function(data) {
    force(data)
    rm(list = ls(values), envir = values)
    list2env(as.list(data), envir = values)
    n <<- nrow(data)
  }
  set <- function(name, value, condition = TRUE, replace = FALSE) {
    if (replace) {
      name <- varlist(name)
    } else if (exists(name, values, inherits = FALSE)) {
      stop("Variable already exists: ", name)
    }
    rows <- rep_len(condition, n) %in% TRUE
    original <- if (replace) values[[name]] else rep(NA, n)
    original[rows] <- rep_len(value, n)[rows]
    values[[name]] <- original
  }
  acmos_command <- function(inputs, output, mode) {
    vars <- varlist(inputs)
    for (v in vars) {
      x <- values[[v]]
      x[x %in% -6] <- .25
      x[x %in% c(-9, -7)] <- 0
      x[x %in% -8] <- .5
      values[[v]] <- x
    }
    values[[output]] <- acmos(do.call(cbind, mget(vars, values)), mode)
  }
  run_line <- function(line) {
    line <- expand(line)
    line <- str_remove(line, "^(qui(etly)?|noisily) ")
    command <- words(line)[1]
    if (command %in% c("timer", "label", "compress", "order", "di", "display")) {
      return(invisible(NULL))
    }
    if (command == "use") {
      if (str_detect(line, "BREADY_Overall.dta")) return(invisible(NULL))
      if (str_detect(line, "fs_ci_prep.dta")) load_data(auxiliary$credit)
      else if (str_detect(line, "Global_variables.dta")) {
        load_data(select(auxiliary$global, ISOCODE, GNIpc_LCU))
      } else stop("Unknown input dataset")
    } else if (command == "keep") {
      # The topic scripts' first keep lists are bookkeeping for Stata exports.
      if (!str_detect(line, "exp_sector")) return(invisible(NULL))
      load_data(get_data()[varlist(str_remove(line, "^keep "))])
    } else if (command == "preserve") {
      preserved <<- get_data()
    } else if (command == "restore") {
      load_data(preserved)
      preserved <<- NULL
    } else if (command == "tempfile") {
      key <- words(line)[2]
      macros[[key]] <- key
    } else if (command == "save") {
      saved[[str_match(line, '"([^"]+)"')[2]]] <- get_data()
    } else if (command == "merge") {
      other <- saved[[str_match(line, '"([^"]+)"')[2]]]
      stopifnot(!is.null(other))
      current <- get_data()
      other <- select(other, ISOCODE, any_of(setdiff(names(other), names(current))))
      load_data(full_join(current, other, by = "ISOCODE",
                          relationship = "one-to-one") |>
        mutate(`_merge` = if_else(ISOCODE %in% current$ISOCODE, 3, 2)))
    } else if (command == "ds") {
      spec <- str_match(line, "^ds ([^,]+)(?:, *(not))?$")
      vars <- varlist(spec[2])
      if (isTRUE(spec[3] == "not")) vars <- setdiff(ls(values), vars)
      macros[["r(varlist)"]] <- paste(vars, collapse = " ")
    } else if (command == "bysort") {
      spec <- str_match(line, "^bysort (\\w+): (?:egen|ereplace) (\\w+) *= *(max|min)\\((\\w+)\\)$")
      stopifnot(!is.na(spec[1]))
      x <- values[[spec[5]]]
      group <- values[[spec[2]]]
      fn <- get(spec[4], baseenv())
      values[[spec[3]]] <- unsplit(lapply(split(x, group), function(x) {
        rep(if (all(is.na(x))) NA else fn(x, na.rm = TRUE), length(x))
      }), group)
    } else if (command == "collapse") {
      stopifnot(str_detect(line, "^collapse \\(lastnm\\).*by\\(ISOCODE\\)$"))
      load_data(get_data() |>
        summarise(across(everything(), ~ last(.x[!missing_value(.x)])),
                  .by = ISOCODE))
    } else if (command %in% c("capture", "cap")) {
      tryCatch(run_line(str_remove(line, "^\\S+ ")), error = function(e) NULL)
    } else if (command %in% c("do", "run")) {
      run_block(get_lines(str_remove_all(str_remove(line, "^(do|run) "), '"')))
    } else if (command == "local") {
      rest <- str_remove(line, "^local ")
      if (startsWith(rest, "++")) {
        key <- str_remove(rest, "^\\+\\+")
        macros[[key]] <- as.integer(macros[[key]]) + 1L
      } else {
        key <- words(rest)[1]
        val <- str_trim(str_sub(rest, nchar(key) + 1L))
        if (startsWith(val, ": word ")) {
          match <- str_match(val, "^: word (.*) of (.*)$")
          val <- words(match[3])[evaluate(match[2])]
        } else if (startsWith(val, "=")) {
          val <- evaluate(str_remove(val, "^= *"))
        }
        macros[[key]] <- str_remove_all(as.character(val), '^"|"$')
      }
    } else if (command %in% c("ACMOS", "TRADE_INDIC_MAKER")) {
      rule <- str_match(line, "^\\S+ ([^,]+), *(.+)$")
      output <- str_match(rule[3], "gen *\\( *(\\w+) *\\)")[2]
      stopifnot(!is.na(output))
      if (command == "ACMOS") {
        mode <- str_trim(str_remove(rule[3], "gen *\\([^)]*\\)"))
        acmos_command(rule[2], output, mode)
      } else {
        values[[output]] <- rep(NA_real_, n)
        for (location in c(100, 200, 300)) {
          vars <- words(rule[2])
          vars <- vars[str_detect(vars, paste0(substr(location, 1, 2), "[0-9]"))]
          if (!length(vars)) next
          acmos_command(paste(vars, collapse = " "), "trade_score", "and")
          set(output, values$trade_score, values$geolocation_value == location, TRUE)
        }
      }
    } else if (command %in% c("gen", "generate", "replace", "clonevar", "egen")) {
      rule <- str_match(line, "^\\S+ +(?:(?:double|float|int|byte|str[0-9]+) +)?(\\w+) *= *(.*)$")
      stopifnot(!is.na(rule[2]))
      expression <- str_remove(rule[3], ", *after\\(\\w+\\)$")
      parts <- str_split_1(expression, " +if +")
      expr <- parts[1]
      condition <- if (length(parts) == 2L) evaluate(parts[2]) else TRUE
      if (command == "egen") {
        spec <- str_match(expr, "^(\\w+) *\\(([^)]*)\\)")
        xs <- mget(varlist(spec[3]), values)
        result <- switch(spec[2], rowmean = rowMeans(do.call(cbind, xs), na.rm = TRUE),
                         rowtotal = rowSums(do.call(cbind, xs), na.rm = TRUE),
                         rowmax = do.call(pmax, c(xs, na.rm = TRUE)),
                         rowmin = do.call(pmin, c(xs, na.rm = TRUE)),
                         mean = mean(xs[[1]], na.rm = TRUE), sd = sd(xs[[1]], na.rm = TRUE),
                         stop("Unsupported egen function ", spec[2]))
        if (str_detect(expr, ", *missing$")) {
          result[rowSums(!is.na(do.call(cbind, xs))) == 0L] <- NA
        }
      } else {
        result <- evaluate(expr)
      }
      if (is.numeric(result)) result[is.nan(result) & !haven::is_tagged_na(result)] <- NA
      set(rule[2], result, condition, command == "replace")
    } else if (command %in% c("ren", "rename")) {
      vars <- words(line)
      groups <- str_match(line, "^\\S+ \\(([^)]+)\\) \\(([^)]+)\\)$")
      if (!is.na(groups[1])) {
        old <- varlist(groups[2])
        new <- words(groups[3])
      } else {
        old <- varlist(vars[2])
        new <- if (vars[3] == "*") str_remove(old, str_remove(vars[2], "^\\*")) else vars[3]
      }
      stopifnot(length(old) == length(new))
      list2env(set_names(mget(old, values), new), envir = values)
      rm(list = setdiff(old, new), envir = values)
    } else if (command == "drop") {
      if (str_starts(line, "drop if ")) {
        condition <- str_remove(line, "^drop if ") |> str_replace_all("\\b_merge\\b", "merge_status")
        values$merge_status <- values[["_merge"]]
        drop_rows <- evaluate(condition)
        rm(list = "merge_status", envir = values)
        load_data(get_data()[!drop_rows, ])
      } else {
        rm(list = varlist(str_remove(line, "^drop ")), envir = values)
      }
    } else if (command == "destring") {
      for (v in varlist(str_match(line, "^destring ([^,]+)")[2])) {
        values[[v]] <- suppressWarnings(as.numeric(values[[v]]))
      }
    } else if (command %in% c("linear_score_calc", "linear_score_thr")) {
      args <- words(line)[-1]
      x <- values[[varlist(args[1])]]
      if (command == "linear_score_calc") {
        limits <- score_thresholds(x)
        values[[paste0(args[1], "_p5")]] <- rep(limits[1], n)
        values[[paste0(args[1], "_p95")]] <- rep(limits[2], n)
        score <- linear_score(x, limits[1], limits[2], trim_outliers(x))
      } else {
        score <- linear_score(x, evaluate(args[2]), evaluate(args[3]))
        values[[paste0(args[1], "_low")]] <- rep_len(evaluate(args[2]), n)
        values[[paste0(args[1], "_high")]] <- rep_len(evaluate(args[3]), n)
      }
      values[[paste0("l_score_", args[1])]] <- score
    } else if (command %in% c("sum", "su", "summarize")) {
      x <- values[[varlist(str_match(line, "^\\S+ ([^,]+)")[2])]]
      for (p in c(1, 5, 10, 25, 50, 75, 90, 95, 99)) {
        macros[[paste0("r(p", p, ")")]] <- percentile(x, p / 100)
      }
    } else if (command == "recode") {
      spec <- str_match(line, "^recode (\\w+) (.*), *gen(?:erate)?\\((\\w+)\\)")
      x <- values[[varlist(spec[2])]]
      pairs <- str_match_all(spec[3], "\\(([-0-9.]+) *= *([-0-9.]+)\\)")[[1]]
      stopifnot(nrow(pairs) > 0)
      y <- x
      for (i in seq_len(nrow(pairs))) y[x %in% as.numeric(pairs[i, 2])] <- as.numeric(pairs[i, 3])
      values[[spec[4]]] <- y
    } else {
      stop("Unsupported command ", command)
    }
  }
  run_block <- function(lines) {
    i <- 1L
    while (i <= length(lines)) {
      line <- lines[i]
      if (str_ends(line, fixed("{"))) {
        depth <- cumsum(str_ends(lines[i:length(lines)], fixed("{")) -
                          str_starts(lines[i:length(lines)], fixed("}")))
        end <- i + match(0L, depth) - 1L
        stopifnot(!is.na(end))
        body <- lines[seq.int(i + 1L, end - 1L)]
        header <- str_trim(str_remove(expand(line), fixed("{")))
        loop <- str_match(header, "^foreach (\\w+) (?:of varlist |of local |in )(.*)$")
        if (!is.na(loop[1])) {
          items <- if (str_detect(header, " of varlist ")) {
            varlist(loop[3])
          } else if (str_detect(header, " of local ")) {
            words(macros[[loop[3]]])
          } else {
            words(loop[3])
          }
          key <- loop[2]
        } else {
          loop <- str_match(header, "^forval(?:ues)? (\\w+) *= *(\\d+)/(\\d+)$")
          if (is.na(loop[1])) stop("Unsupported loop ", header)
          key <- loop[2]
          items <- seq.int(as.integer(loop[3]), as.integer(loop[4]))
        }
        for (item in items) {
          macros[[key]] <- item
          run_block(body)
        }
        i <- end
      } else {
        tryCatch(run_line(line), error = function(e) {
          stop(conditionMessage(e), "\n  ", line, call. = FALSE)
        })
      }
      i <- i + 1L
    }
  }

  run_block(get_lines(file))
  get_data()
}
