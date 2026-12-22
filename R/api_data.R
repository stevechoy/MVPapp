# Datasets and populations: the Data Input / Data Exploration pages and the
# Variability page's summaries, from R. Same helpers as the app.

# A data frame, or a .csv / tab-delimited .txt file read as the app does
read_dataset <- function(data) {
  if (is.data.frame(data)) return(as.data.frame(data))
  if (!is.character(data) || length(data) != 1) {
    stop("`data` must be a data frame or the path of a .csv or .txt file.", call. = FALSE)
  }
  path <- path.expand(data)
  if (!file.exists(path)) stop("File not found: ", data, call. = FALSE)
  ext <- tolower(sub(".*\\.", "", basename(path)))
  out <- switch(ext,
                csv = data.table::fread(path, sep = ","),
                txt = data.table::fread(path, sep = "\t"),
                stop("`data` must be a .csv or a tab-delimited .txt file.", call. = FALSE))
  as.data.frame(out)
}

# TIME and DV as numbers, as the app makes them for its plots: with "." for a missing value (as in NONMEM
# datasets) they are read as text, and ggplot2 would place each value as a category. A column without any
# number (a categorical DV, dates) stays as it is; other text that is lost is reported.
numeric_columns <- function(d, columns = c("TIME", "DV")) {
  for (nm in intersect(columns, names(d))) {
    x <- d[[nm]]
    if (is.numeric(x)) next
    txt <- trimws(as.character(x))
    num <- suppressWarnings(as.numeric(txt))
    if (all(is.na(num))) next
    lost <- unique(txt[is.na(num) & !is.na(txt) & !txt %in% c("", ".", "NA", "NaN")])
    if (length(lost)) {
      message(nm, ": values that are not numbers are treated as missing (",
              paste(utils::head(lost, 5), collapse = ", "), if (length(lost) > 5) ", ...", ").")
    }
    d[[nm]] <- num
  }
  d
}

#' Prepare a dataset as the app's Data Input page
#'
#' Reads a NONMEM-style dataset and applies the Data Input page's options, so
#' that plots, NCA and overlays see the same data as in the app: column names
#' in upper case and without `#`/`@`, `CMT`, `ID` and `TIME` columns created
#' when missing (from e.g. `USUBJID` or `TAFD`), BLQ rows removed, change from
#' baseline columns (`DV_CFB`, `DV_CFBPCT`) added, and optional filters (the
#' app's code editor). `TIME` and `DV` are read as numbers, also when missing
#' values are written as `.`, as in NONMEM datasets.
#'
#' @param data A data frame, or the path of a `.csv` (or tab-delimited
#'   `.txt`) file.
#' @param ... Filters, as in [dplyr::filter()], e.g. `DOSE == 100, CMT == 2`.
#' @param remove_dosing Remove dosing rows (`EVID >= 1`).
#' @param remove_blq Remove BLQ observations (`BLQ >= 1`).
#' @param cfb Add change from baseline columns: `DV_CFB` and `DV_CFBPCT`
#'   from the first observed `DV` per `ID` and `CMT`.
#' @param one_per_subject Keep one row per `ID`.
#' @param numeric Convert all columns to numbers (text becomes `NA`).
#'
#' @returns A data frame.
#' @seealso [mvp_data_summary()], [mvp_data_plot()], [mvp_corr_plot()],
#'   [mvp_hist_plot()], [mvp_nca()]
#' @examples
#' d <- data.frame(id = rep(1:2, each = 3), time = rep(c(0, 1, 2), 2),
#'                 dv = c(10, 8, 5, 12, 9, 7), dose = rep(c(50, 100), each = 3))
#' mvp_data(d)
#' mvp_data(d, DOSE == 100)
#' @export
mvp_data <- function(data, ..., remove_dosing = FALSE, remove_blq = TRUE, cfb = TRUE,
                     one_per_subject = FALSE, numeric = FALSE) {
  d <- apply_data_options(read_dataset(data), evid_filter = isTRUE(remove_dosing), blq_filter = isTRUE(remove_blq),
                          all_numeric = isTRUE(numeric))
  attr(d, "renamed_duplicates") <- NULL
  d <- numeric_columns(d)
  if (...length()) d <- dplyr::filter(d, ...)
  if (isTRUE(one_per_subject) && "ID" %in% names(d)) d <- dplyr::distinct(d, ID, .keep_all = TRUE)
  if (isTRUE(cfb)) {
    d <- add_cfb_columns(d)
    attr(d, "cfb") <- NULL
  }
  as.data.frame(d)
}

# Filters given as text (for the MCP tools): "DOSE == 100 & CMT == 2",
# "SEX != 1", "ARM in A, B", 'ARM == "B and C"' (quotes keep values with &, ; ,
# or "and" whole). Parsed, never evaluated as R code.
# column, operator, value(s)
filter_pattern <- "^([A-Za-z_.][A-Za-z0-9_.]*)\\s*(==|!=|>=|<=|>|<|=|\\bin\\b|\\bnot in\\b)\\s*(.+)$"
# Filter a dataset with a text filter ("DOSE == 100 & CMT == 2"): parsed, never evaluated
filter_by_text <- function(d, filter) {
  if (is.null(filter) || !nzchar(trimws(filter))) return(d)
  # quoted values ("B and C", 'x & y') are kept whole: they are set aside while splitting
  quoted <- regmatches(filter, gregexpr("\"[^\"]*\"|'[^']*'", filter))[[1]]
  masked <- filter
  for (i in seq_along(quoted)) masked <- sub(quoted[i], paste0("\001", i, "\001"), masked, fixed = TRUE)
  unmask <- function(x) {
    for (i in seq_along(quoted)) x <- gsub(paste0("\001", i, "\001"), quoted[i], x, fixed = TRUE)
    x
  }
  conds <- trimws(strsplit(masked, "&|;|\\band\\b", perl = TRUE)[[1]])
  conds <- conds[nzchar(conds)]
  keep <- rep(TRUE, nrow(d))
  for (cond in conds) {
    m <- regmatches(cond, regexec(filter_pattern, cond, perl = TRUE))[[1]]
    if (!length(m)) {
      stop("Cannot read the filter '", unmask(cond), "'. Use e.g. 'DOSE == 100 & CMT == 2' or 'ARM in A, B'.", call. = FALSE)
    }
    col <- toupper(m[2]); op <- m[3]
    val <- vapply(trimws(strsplit(m[4], ",")[[1]]), function(v) gsub("^[\"']|[\"']$", "", trimws(unmask(v))),
                  character(1), USE.NAMES = FALSE)
    if (!col %in% names(d)) {
      stop("The filter's column '", m[2], "' is not in the dataset. Columns: ", paste(names(d), collapse = ", "),
           call. = FALSE)
    }
    x <- d[[col]]
    num <- suppressWarnings(as.numeric(val))
    v <- if (is.numeric(x) && !anyNA(num)) num else val
    if (!is.numeric(x)) x <- as.character(x)
    ok <- switch(op,
                 "==" = , "=" = x %in% v, "in" = x %in% v,
                 "!=" = !x %in% v, "not in" = !x %in% v,
                 ">" = x > v[1], ">=" = x >= v[1], "<" = x < v[1], "<=" = x <= v[1])
    keep <- keep & !is.na(ok) & ok
  }
  d[keep, , drop = FALSE]
}

# One table row per variable: the app's summary statistics, as numbers
summary_table <- function(d) {
  s <- calc_summary_stats(d, transpose = TRUE, comma_format = FALSE, replace_non_numeric_to_NA = FALSE)
  s <- as.data.frame(s, check.names = FALSE)
  names(s)[1] <- "variable"
  s[-1] <- lapply(s[-1], function(v) suppressWarnings(as.numeric(as.character(v))))
  rownames(s) <- NULL
  s
}

#' Summary statistics of a dataset
#'
#' The Data Exploration page's summary statistics: one row per subject (the
#' first row of each `ID`), then the minimum, percentiles, median, mean,
#' maximum, CV% and geometric mean of each numeric column.
#'
#' @param data A data frame (e.g. from [mvp_data()]) or the path of a file.
#' @param columns Columns to summarise (default: all numeric columns).
#'
#' @returns A data frame with one row per column of `data`.
#' @seealso [mvp_population_summary()]
#' @examples
#' d <- data.frame(ID = 1:20, WT = seq(50, 107, 3), AGE = 31:50)
#' mvp_data_summary(d)
#' @export
mvp_data_summary <- function(data, columns = NULL) {
  d <- read_dataset(data)
  if (!is.null(columns)) {
    check_columns(d, columns)
    d <- d[, unique(c(intersect("ID", names(d)), columns)), drop = FALSE]
  }
  summary_table(d)
}

#' Correlation and histogram plots of a dataset
#'
#' The Data Exploration page's "Corr. Plot" (pairs plot with linear fits;
#' needs the GGally package) and "Covariate Histograms", with one row per
#' subject. They also work on a population from [mvp_population()], e.g. to
#' look at the sampled covariates.
#'
#' @param data A data frame (e.g. from [mvp_data()] or [mvp_population()]),
#'   or the path of a file.
#' @param columns Columns to plot.
#' @param color Optional column to colour by (correlation plot).
#' @param binwidth Width of the histogram bars.
#'
#' @returns A ggplot (GGally `ggmatrix` for the correlation plot).
#' @seealso [mvp_data()], [mvp_data_plot()]
#' @examples
#' d <- data.frame(ID = 1:30, WT = seq(50, 108, 2), AGE = rep(c(30, 40, 50), 10))
#' mvp_hist_plot(d, c("WT", "AGE"), binwidth = 5)
#' if (requireNamespace("GGally", quietly = TRUE)) mvp_corr_plot(d, c("WT", "AGE"))
#' @export
mvp_corr_plot <- function(data, columns, color = NULL) {
  d <- read_dataset(data)
  check_columns(d, c("ID", columns, color))
  if (length(columns) < 2) stop("`columns` must name at least 2 columns.", call. = FALSE)
  draw_correlation_plot(d, corr_variables = columns, color_sep = color %||% "", catcov_threshold = 10)
}

#' @rdname mvp_corr_plot
#' @export
mvp_hist_plot <- function(data, columns, binwidth = 5) {
  d <- read_dataset(data)
  check_columns(d, c("ID", columns))
  check_number(binwidth, "binwidth", "a positive number", min = 0, above = TRUE)
  draw_histogram_plot(d, hist_variables = columns, bin_size = binwidth)
}

# The population of a simulation or a population data frame
population_of <- function(x) {
  if (inherits(x, "mvp_sim")) {
    if (is.null(x$population)) stop("This simulation has no population (a typical subject).", call. = FALSE)
    return(x$population)
  }
  if (!is.data.frame(x) || !"ID" %in% names(x)) {
    stop("`x` must be a population from mvp_population() or a result of mvp_simulate().", call. = FALSE)
  }
  x
}

#' Summary and plots of a virtual population
#'
#' The Variability page's "Summary Statistics" and "Plots" tabs: summary
#' statistics of the sampled subjects (all, and males and females), the
#' age and weight distributions by sex, and the distribution of a custom
#' covariate with its median and 95% range.
#'
#' @param x A population from [mvp_population()], or a population result of
#'   [mvp_simulate()].
#' @param by_sex Also summarise males and females separately (when both are
#'   present).
#' @param var `NULL` (default) for the age and weight plot (needs a
#'   database population); or a covariate, e.g. `"CRCL"`, for its
#'   distribution.
#'
#' @returns `mvp_population_summary()`: a data frame with a `group` column
#'   (`"All (n = 200)"`, `"Males (n = 98)"`, ...) and one row per covariate.
#'   `mvp_population_plot()`: a plot.
#' @seealso [mvp_population()], [mvp_covariate()], [mvp_corr_plot()]
#' @examples
#' pop <- mvp_population(100, db = "NHANES", seed = 1,
#'                       covariates = list(CRCL = mvp_covariate("normal", mean = 100, sd = 20)))
#' mvp_population_summary(pop)
#' mvp_population_plot(pop)
#' mvp_population_plot(pop, "CRCL")
#' @export
mvp_population_summary <- function(x, by_sex = TRUE) {
  pop <- population_of(x)
  if (ncol(pop) < 2) {
    stop("The population has no covariates to summarise (no database or custom covariates).", call. = FALSE)
  }
  units <- c(AGE = "AGE (y)", WT = "WT (kg)", HT = "HT (cm)", BSA = "BSA (m2)", BMI = "BMI (kg/m2)")
  one <- function(d, label) {
    s <- summary_table(d)
    s$variable <- ifelse(s$variable %in% names(units), units[s$variable], s$variable)
    cbind(group = paste0(label, " (n = ", length(unique(d$ID)), ")"), s)
  }
  out <- one(pop, "All")
  if (isTRUE(by_sex) && "SEX" %in% names(pop) && all(c(0, 1) %in% pop$SEX)) {
    out <- rbind(out, one(pop[pop$SEX == 0, , drop = FALSE], "Males"),
                 one(pop[pop$SEX == 1, , drop = FALSE], "Females"))
  }
  rownames(out) <- NULL
  out
}

#' @rdname mvp_population_summary
#' @export
mvp_population_plot <- function(x, var = NULL) {
  pop <- population_of(x)
  if (is.null(var)) {
    if (!all(c("AGE", "WT", "SEX") %in% names(pop))) {
      stop("The age and weight plot needs a database population (AGE, WT, SEX). Give `var` to plot a covariate.",
           call. = FALSE)
    }
    return(print_demog_plots(pop))
  }
  check_columns(pop, var)
  if (length(var) != 1 || !is.numeric(pop[[var]])) stop("`var` must be one numeric covariate.", call. = FALSE)
  suppressMessages(print_cov_plot(pop[, var, drop = FALSE]))
}
