# MCP server: the scripting API as tools for AI assistants (via 'mcptools' and
# 'ellmer', both in Suggests). Each tool is a thin wrapper around an mvp_*()
# function; compiled models and results are kept in the server's memory under
# short ids ("m1", "s1", ...) so that later tool calls can refer to them.

#-------------------------------------------------------------------------------
# Helpers
#-------------------------------------------------------------------------------

# A data frame as a plain-text table, numbers to 4 significant digits
mcp_table <- function(df, max_rows = 40) {
  df <- as.data.frame(df)
  n  <- nrow(df)
  if (n > max_rows) df <- utils::head(df, max_rows)
  num <- vapply(df, is.numeric, logical(1))
  df[num] <- lapply(df[num], signif, digits = 4)
  out <- paste(utils::capture.output(print(df, row.names = FALSE)), collapse = "\n")
  if (n > max_rows) out <- paste0(out, "\n... (", n - max_rows, " more rows; save the data to see all)")
  out
}

# One tool answer from several lines of text
mcp_lines <- function(...) paste(c(...), collapse = "\n")

# The value of an R call and its warnings, which an MCP answer would otherwise lose:
# list(value, notes), with the notes as lines for mcp_lines()
with_warnings <- function(expr) {
  notes <- character()
  value <- withCallingHandlers(expr, warning = function(w) {
    notes <<- c(notes, paste0("Warning (tell the user): ", conditionMessage(w)))
    invokeRestart("muffleWarning")
  })
  list(value = value, notes = unique(notes))
}

# A new file name inside the output folder (no directories from the caller). An
# existing file is never replaced: result ids start again at each server start and
# the output folder may be kept between sessions, so "-2", "-3", ... is added.
mcp_output_path <- function(output_dir, file_name, default, ext) {
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  name <- if (is.null(file_name) || !nzchar(file_name)) default else basename(file_name)
  name <- gsub("[^A-Za-z0-9._-]", "_", name)
  if (!grepl(paste0("\\.", ext, "$"), name, ignore.case = TRUE)) name <- paste0(name, ".", ext)
  path <- file.path(normalizePath(output_dir, mustWork = TRUE), name)
  stem <- sub(paste0("\\.", ext, "$"), "", path, ignore.case = TRUE)
  i <- 1
  while (file.exists(path)) {
    i <- i + 1
    path <- paste0(stem, "-", i, ".", ext)
  }
  path
}

# Tool arguments arrive as JSON values. mcptools flattens arrays of objects into a
# plain vector (losing the keys), so the tools avoid them: named values are given as
# "CL = 3, VC = 10" and dosing regimens as an object of parallel arrays
mcp_vector <- function(x) if (is.null(x)) NULL else unlist(x, use.names = FALSE)

# "CL = 3, VC = 10" (or a named list / vector) -> list(CL = 3, VC = 10)
mcp_named_values <- function(x, what) {
  if (is.null(x) || length(x) == 0) return(NULL)
  if (!is.null(names(x)) && all(nzchar(names(x)))) return(lapply(as.list(x), function(v) as.numeric(unlist(v))))
  x <- trimws(unlist(strsplit(paste(unlist(x), collapse = ","), "[,;\n]")))
  x <- x[nzchar(x)]
  if (length(x) == 0) return(NULL)
  ok <- grepl("^[A-Za-z._][A-Za-z0-9._]*\\s*[=:]\\s*[-+0-9.eE]+$", x)
  if (!all(ok)) {
    stop("`", what, "` must look like \"CL = 3, VC = 10\"; could not read: ", paste(x[!ok], collapse = ", "),
         call. = FALSE)
  }
  nm  <- trimws(sub("[=:].*$", "", x))
  val <- as.numeric(trimws(sub("^[^=:]*[=:]", "", x)))
  stats::setNames(as.list(val), nm)
}

# Dosing regimens as parallel arrays: list(amt = c(100, 50), ii = c(0, 168), ...)
mcp_doses <- function(doses) {
  if (is.null(doses) || length(doses) == 0) return(NULL)
  d <- lapply(as.list(doses), function(v) unlist(v, use.names = FALSE))
  if (is.null(d$amt)) stop("`doses` needs `amt` (one value per regimen).", call. = FALSE)
  k <- length(d$amt)
  bad <- names(d)[vapply(d, function(v) !is.null(v) && !length(v) %in% c(1, k), logical(1))]
  if (length(bad)) {
    stop("In `doses`, ", paste(bad, collapse = ", "), " must have one value per regimen (", k, ").", call. = FALSE)
  }
  rows <- lapply(seq_len(k), function(i) {
    get <- function(col, default) {
      v <- d[[col]]
      if (is.null(v)) return(default)
      v <- if (length(v) == 1) v else v[i]
      if (is.na(v) || identical(v, "")) default else v
    }
    mvp_dose(amt = as.numeric(d$amt[i]), ii = as.numeric(get("ii", 0)), n = as.numeric(get("n", 1)),
             start = as.numeric(get("start", 0)), cmt = get("cmt", NULL), tinf = as.numeric(get("tinf", 0)))
  })
  do.call(c, rows)
}

# Sampling times from the tool arguments: explicit times, else a grid to `end` every `every`
mcp_times <- function(end, every, times) {
  if (!is.null(times) && length(times) > 0) return(mvp_times(times = as.numeric(mcp_vector(times))))
  mvp_times(end = end %||% 24, every = every %||% 1)
}

# A population (mvp_population()) from the tool's population object, with the app's defaults
mcp_population <- function(population) {
  if (is.null(population) || length(population) == 0) return(NULL)
  p <- as.list(population)
  rng <- function(lo, hi, default) {
    if (is.null(p[[lo]]) && is.null(p[[hi]])) return(default)
    c(p[[lo]] %||% default[1], p[[hi]] %||% default[2])
  }
  db <- p$db %||% "None"
  if (is.numeric(p$n) && length(p$n) == 1 && p$n > max_sim_n) {
    stop("At most ", max_sim_n, " subjects (as in the app). For larger populations, run mvp_simulate() ",
         "from R.", call. = FALSE)
  }
  covs <- NULL
  if (length(p$covariates)) {
    rows <- p$covariates
    if (is.data.frame(rows)) rows <- split(rows, seq_len(nrow(rows)))
    covs <- lapply(rows, function(r) {
      r <- lapply(as.list(r), function(v) if (length(v) == 1 && is.na(v)) NULL else v)
      mvp_covariate(r$dist %||% "normal", mean = r$mean, sd = r$sd, gmean = r$gmean, gsd = r$gsd, min = r$min,
                    max = r$max, percent = r$percent %||% 50, values = c(r$value1 %||% 1, r$value2 %||% 0))
    })
    names(covs) <- vapply(rows, function(r) as.character(r$name %||% ""), character(1))
  }
  data <- if (!is.null(p$data_file) && nzchar(p$data_file)) mvp_data(p$data_file)
  # with one age limit only, the database's own limit is the other; without any, mvp_population()'s default
  age <- if (db != "None" && !(is.null(p$age_min) && is.null(p$age_max))) {
    rng("age_min", "age_max", db_age_limits(db) / 12)
  }
  mvp_population(n = p$n %||% 20, db = db, age = age,
                 wt = rng("wt_min", "wt_max", c(0, 200)), bmi = rng("bmi_min", "bmi_max", c(0, 70)),
                 prop_male = p$prop_male %||% 0.5, seed = p$seed %||% 1234, covariates = covs,
                 data = data, data_columns = if (!is.null(data)) unlist(p$data_columns))
}

# What was simulated, so that the assistant can report its assumptions
mcp_settings_text <- function(sim) {
  ev  <- as.data.frame(sim$events)
  ev  <- ev[, intersect(c("time", "amt", "cmt", "ii", "addl", "tinf", "rate"), names(ev)), drop = FALSE]
  # a single dose has no interval
  if ("addl" %in% names(ev)) ev$ii[ev$addl == 0] <- 0 else ev$ii <- NULL
  p   <- unlist(as.list(mrgsolve::param(sim$model)))
  # a covariate of the population replaces the parameter of the same name, subject by subject
  shown   <- as.character(signif(p, 4))
  by_subj <- names(p) %in% setdiff(names(sim$population), "ID")
  shown[by_subj] <- "each subject's own"
  t   <- sim$times
  mw  <- sim$settings$mw
  out <- c(paste0("Dosing used (time, amount, compartment; addl = additional doses after the first)",
                  if (!is.null(mw$mw)) paste0(", amounts after dividing by MW ", mw$mw, " and multiplying by ",
                                              mw$mw_factor),
                  if (isTRUE(sim$settings$wt_based_dosing)) {
                    wt <- sim$settings$wt_name
                    paste0(", amounts per kg (multiplied by ",
                           if (wt %in% names(sim$population)) paste0("each subject's ", wt) else
                             paste0(wt, " = ", signif(p[wt], 4)), ")")
                  },
                  if (isTRUE(sim$settings$model_dur)) ", infusion duration from the model code (D_)",
                  if (isTRUE(sim$settings$model_rate)) ", infusion rate from the model code (R_)", ":"),
           mcp_table(ev),
           paste0("Parameters used: ", paste(names(p), shown, sep = " = ", collapse = ", "),
                  if (identical(sim$type, "sensitivity")) paste0(" (", sim$settings$param, " varied as listed)")),
           paste0("Sampling: ", length(t), " times from ", min(t), " to ", max(t), " (model time units)"))
  if (!is.null(sim$population) && ncol(sim$population) > 1) {
    pop <- sim$population
    covs <- setdiff(names(pop)[vapply(pop, is.numeric, logical(1))], c("ID", "AGEMO", "HT", "BSA", "SEX"))
    out <- c(out, paste0("Population: ", nrow(pop), " subjects; ",
                         paste(vapply(covs, function(v) paste0(v, " ",
                                                               paste(signif(range(pop[[v]]), 3), collapse = "-")),
                                      character(1)), collapse = ", ")))
  }
  if (identical(sim$type, "population")) {
    diag_text <- function(m) {
      m <- matrix_with_labels(m)
      if (!length(m)) return("none")
      v <- diag(m)
      nm <- rownames(m) %||% paste0("[", seq_along(v), "]")
      paste0(paste(nm, signif(v, 4), sep = " = ", collapse = ", "),
             if (any(m[upper.tri(m)] != 0)) " (with covariances)")
    }
    out <- c(out, paste0("Variability used (variances): OMEGA ", diag_text(mrgsolve::omat(sim$model)),
                         "; SIGMA ", diag_text(mrgsolve::smat(sim$model))))
  }
  out
}

#-------------------------------------------------------------------------------
# Tools
#-------------------------------------------------------------------------------

#' MVPapp tools for AI assistants (MCP)
#'
#' `mvp_mcp_server()` starts a Model Context Protocol (MCP) server whose tools
#' run MVPapp's simulations, sensitivity analyses, NCA and plots, so that an AI
#' assistant (e.g. Claude Desktop or Claude Code) can answer requests such as
#' "simulate a 2-compartment model in 100 NHANES children and give me the plot
#' and the reproducible bundle". `mvp_mcp_tools()` returns the tools, e.g. to
#' use them with an 'ellmer' chat directly.
#'
#' @param output_dir Folder for the files the tools write (plots, data,
#'   bundles, NCA reports). Defaults to a folder in [tempdir()], which is
#'   deleted when the server stops; set it to keep the files.
#' @param prompts_path Path to an R file with the AI-translation prompts, as in
#'   [run_mvp()]. Default: the prompts installed with MVPapp. Used when a model
#'   has to be translated to mrgsolve (see Details).
#' @param max_retries How many times the assistant is asked to fix code that does
#'   not compile before it is told to stop and ask the user.
#' @param ... Passed to [mcptools::mcp_server()], e.g. `type = "http"`.
#'
#' @details Needs the 'mcptools' and 'ellmer' packages. Models are compiled on
#'   the computer running the server, which needs a C++ compiler (as for the
#'   app). Compiled models and results are kept in memory while the server
#'   runs and are referred to by ids (`m1`, `s1`, ...).
#'
#'   **Your own models.** `mvp_load_model` takes a template, mrgsolve code, or a
#'   model file: an mrgsolve `.cpp` file, code saved from the app's editor, a
#'   NONMEM control stream, or a PDF/text file describing a model. A NONMEM model
#'   with its `.ext` file is translated with 'nonmem2mrgsolve' (if installed),
#'   as in the app. Otherwise the tool returns the app's translation prompts, so
#'   the assistant translates the model itself (no API key needed), and code
#'   that does not compile comes back with the compiler's errors and the app's
#'   fixing prompt. A paper or model file attached to the conversation (which
#'   the server cannot open) is translated the same way: `attachment` = its name
#'   returns the instructions, and the assistant translates what it reads. For
#'   NONMEM models, the loaded model is compared with the
#'   final estimates in the `.ext` file. Translated code is saved in
#'   `output_dir`. `mvp_translate` writes NONMEM or rxode2 code with the app's
#'   prompts and checks it before saving it.
#'
#'   **Model code runs on this computer.** Compiling mrgsolve code (and
#'   checking rxode2 code with rxode2) runs that code in the server's R
#'   session, as running it yourself would. Code translated by an assistant
#'   from a paper or file of unknown origin should be read before it is used,
#'   as the app's AI translation should.
#'
#'   **Files.** Plots, data, bundles and reports are saved in `output_dir`, and
#'   an existing file is never replaced (`-2`, `-3`, ... is added to the name),
#'   so a folder kept between sessions keeps earlier results. Populations are
#'   limited to 5000 subjects, as in the app.
#'
#'   The tools: `mvp_guide`, `mvp_list_templates`, `mvp_load_model`, `mvp_translate`,
#'   `mvp_simulate`, `mvp_population`, `mvp_sensitivity`, `mvp_batch`,
#'   `mvp_exposures`, `mvp_target`, `mvp_compare`, `mvp_plot`,
#'   `mvp_save_data`, `mvp_bundle`, `mvp_open_in_app`, `mvp_fetch_paper`, `mvp_prepare_data`,
#'   `mvp_data_summary`, `mvp_plot_dataset` and `mvp_nca`. Most call the
#'   scripting function of the same name (see [mvp_simulate()]);
#'   `mvp_population` gives [mvp_population_summary()] and
#'   [mvp_population_plot()], `mvp_prepare_data` [mvp_data()], and
#'   `mvp_plot_dataset` also draws [mvp_corr_plot()] and [mvp_hist_plot()].
#'   `mvp_guide` returns the assistant guide (`SKILL.md`).
#'
#'   Data files are read as on the app's Data Input page ([mvp_data()]:
#'   upper-case column names, BLQ rows removed, ...). Filters are given as
#'   text, e.g. `"DOSE == 100 & CMT == 2"`, and are parsed, never evaluated as
#'   R code.
#'
#' @section Configuration:
#' [mvp_mcp_config()] writes and tests these settings for you. Claude Desktop
#' (`claude_desktop_config.json`):
#' ```json
#' {
#'   "mcpServers": {
#'     "mvpapp": {
#'       "command": "Rscript",
#'       "args": ["--no-init-file", "-e", "MVPapp::mvp_mcp_server(output_dir = '~/MVP-outputs')"]
#'     }
#'   }
#' }
#' ```
#' On Windows, R is usually not on the `PATH`: use the full path of
#' `Rscript.exe`. `--no-init-file` keeps output from `.Rprofile` out of the
#' connection, which carries only the server's messages.
#'
#' Claude Code (in a terminal):
#' ```bash
#' claude mcp add mvpapp -- Rscript --no-init-file -e "MVPapp::mvp_mcp_server(output_dir = '~/MVP-outputs')"
#' ```
#' The `SKILL.md` shipped in `system.file("ai", package = "MVPapp")` tells an
#' assistant how to use the tools (or the R functions) well.
#'
#' @returns `mvp_mcp_tools()`: a list of `ellmer` tool definitions.
#'   `mvp_mcp_server()`: does not return while the server runs.
#' @seealso [mvp_simulate()] and the other scripting functions.
#' @examples
#' \donttest{
#' if (requireNamespace("ellmer", quietly = TRUE)) {
#'   tools <- mvp_mcp_tools()
#'   vapply(tools, function(t) t@name, character(1))
#' }
#' }
#' @export
mvp_mcp_tools <- function(output_dir = file.path(tempdir(), "mvp-mcp"), prompts_path = NULL, max_retries = 3) {
  rlang::check_installed("ellmer", reason = "to define MCP tools.")
  output_dir <- full_path(output_dir)
  state <- new.env(parent = emptyenv())
  state$models  <- list()
  state$results <- list()

  new_id <- function(kind) {
    store <- if (kind == "m") state$models else state$results
    paste0(kind, length(store) + 1)
  }
  get_model <- function(model_id) {
    m <- state$models[[model_id %||% ""]]
    if (is.null(m)) stop("No model '", model_id, "'. Load one with mvp_load_model first",
                         if (length(state$models)) paste0(" (loaded: ", paste(names(state$models), collapse = ", "),
                                                          ")"),
                         ".", call. = FALSE)
    m
  }
  get_result <- function(result_id) {
    r <- state$results[[result_id %||% ""]]
    if (is.null(r)) stop("No result '", result_id, "'",
                         if (length(state$results)) paste0(" (available: ",
                                                           paste(names(state$results), collapse = ", "), ")"),
                         ".", call. = FALSE)
    r
  }
  keep_result <- function(x) {
    id <- new_id("s")
    state$results[[id]] <- x
    id
  }
  # datasets are prepared as on the app's Data Input page, then filtered
  read_data <- function(path, filter = NULL) {
    d <- filter_by_text(mvp_data(path), filter)
    if (!nrow(d)) stop("No rows left after the filter '", filter, "'.", call. = FALSE)
    d
  }
  # observed data for plots and app sessions (the tools' data_* arguments)
  observed_data <- function(data_file, data_y = NULL, data_filter = NULL, data_cmt = NULL, data_color = NULL,
                            data_median = FALSE, data_median_by = NULL) {
    if (is.null(data_file)) return(NULL)
    mvp_observed(read_data(data_file, data_filter), y = data_y %||% "DV", cmt = if (length(data_cmt)) unlist(data_cmt),
                 color = data_color, median = isTRUE(data_median), median_by = data_median_by)
  }
  save_plot <- function(p, file_name, default, width = 8, height = 5) {
    path <- mcp_output_path(output_dir, file_name, default, "png")
    ggplot2::ggsave(path, p, width = width %||% 8, height = height %||% 5, dpi = 150)
    list(ellmer::ContentText(paste0("Plot saved to ", path)), ellmer::content_image_file(path, resize = "none"))
  }
  get_results <- function(result_ids, names = NULL) {
    ids <- mcp_vector(result_ids)
    sims <- lapply(ids, get_result)
    nm <- mcp_vector(names)
    names(sims) <- if (length(nm) == length(ids)) nm else ids
    sims
  }

  t <- ellmer::type_string; n <- ellmer::type_number; b <- ellmer::type_boolean; i <- ellmer::type_integer
  opt_t <- function(d) t(d, required = FALSE)
  opt_n <- function(d) n(d, required = FALSE)
  opt_b <- function(d) b(d, required = FALSE)
  name_value <- function(d) opt_t(d)
  num_array <- function(d) ellmer::type_array(n(), d, required = FALSE)
  dose_items <- ellmer::type_object(
    paste("Dosing regimens as parallel arrays, one entry per regimen. A 100 mg loading dose then 50 mg weekly x 12",
          "from week 1: {amt: [100, 50], ii: [0, 168], n: [1, 12], start: [0, 168]}"),
    amt   = ellmer::type_array(n(), "Dose amounts (model amount units, e.g. mg)"),
    ii    = num_array("Dosing intervals (model time units, e.g. hours); needed when n > 1"),
    n     = num_array("Total number of doses of each regimen (default 1)"),
    start = num_array("Time of the first dose of each regimen (default 0)"),
    cmt   = ellmer::type_array(t(), "Dosing compartment names (default: the model's first compartment)",
                               required = FALSE),
    tinf  = num_array("Infusion durations (0 = bolus/oral)"),
    .required = FALSE)
  sim_args <- list(
    model_id = t("Id of a model from mvp_load_model, e.g. 'm1'"),
    doses    = dose_items,
    end      = opt_n("Last sampling time (model time units, usually hours; default 24)"),
    every    = opt_n("Time between samples (default 1)"),
    times    = ellmer::type_array(n(), "Explicit sampling times (instead of end/every)", required = FALSE),
    params   = name_value("Parameter values to change for this run, e.g. 'CL = 3, VC = 10'"),
    time_unit = ellmer::type_enum(c("hours", "days", "weeks", "months"), "Unit of the x axis of plots (default hours)",
                                  required = FALSE),
    mw       = opt_n(paste("Molecular weight (g/mol) to convert doses: each dose is divided by mw and multiplied by",
                           "mw_factor (e.g. mg to nmol for a model in nmol). Omit to use doses as given")),
    mw_factor = opt_n("Multiplication factor for mw (default 1e6: mg to nmol)"),
    weight_based = opt_b("Doses are per kg (multiplied by WT)"),
    model_duration = opt_b(paste("Infusion duration set in the model code (D_), as the app's Transform Dose option",
                                 "(default: on when the model code sets D_)")),
    model_rate = opt_b("Infusion rate set in the model code (R_) (default: on when the model code sets R_)")
  )
  population_type <- function(description) {
    ellmer::type_object(
    description,
    n = n("Number of subjects"),
    db = ellmer::type_enum(c("None", "NHANES", "CDC", "WHO"),
                           "Virtual patient database (default None: no covariates)", required = FALSE),
    age_min = opt_n("Minimum age in years (if only age_max is given: the database's youngest)"),
    age_max = opt_n(paste("Maximum age in years (inclusive, compared in months; if only age_min is given: the",
                          "database's oldest)")),
    wt_min = opt_n("Minimum weight (kg)"), wt_max = opt_n("Maximum weight (kg)"),
    bmi_min = opt_n("Minimum BMI"), bmi_max = opt_n("Maximum BMI"),
    prop_male = opt_n("Proportion of males, 0-1 (default 0.5)"),
    seed = opt_n("Seed for sampling subjects (default 1234)"),
    covariates = ellmer::type_array(ellmer::type_object(
      name = t("Covariate name as in the model, e.g. 'CRCL'"),
      dist = ellmer::type_enum(c("normal", "lognormal", "uniform", "binary"), "Distribution"),
      mean = opt_n("normal: mean"), sd = opt_n("normal: SD"),
      gmean = opt_n("lognormal: geometric mean (median)"), gsd = opt_n("lognormal: geometric SD (>= 1)"),
      min = opt_n("uniform: minimum"), max = opt_n("uniform: maximum"),
      percent = opt_n("binary: % of subjects with value1"), value1 = opt_n("binary: value 1 (default 1)"),
      value2 = opt_n("binary: value 2 (default 0)")),
      "Extra covariates drawn from distributions (the app's Covariate Distributions)", required = FALSE),
    data_file = opt_t("CSV dataset to sample covariates from (one row per subject is used)"),
    data_columns = ellmer::type_array(t(), "Columns of data_file to sample, e.g. ['WT', 'CRCL']", required = FALSE),
    .required = FALSE)
  }
  filter_help <- paste("e.g. 'DOSE == 100 & CMT == 2' or 'ARM in A, B' (==, !=, <, <=, >, >=, in, not in);",
                       "quote values with &, commas or 'and': 'ARM == \"B and C\"'")
  # observed data arguments (mvp_plot, mvp_compare, mvp_open_in_app)
  obs_args <- list(
    data_file   = opt_t(paste("CSV of observed data to overlay (columns ID, TIME and data_y; TIME in model time",
                              "units). Read as on the app's Data Input page: upper-case column names, BLQ rows",
                              "removed")),
    data_y      = opt_t("Observed column to overlay (default DV)"),
    data_filter = opt_t(paste("Filter the observed data,", filter_help)),
    data_cmt    = ellmer::type_array(n(), "Only overlay observed rows with these CMT values", required = FALSE),
    data_median = opt_b("Add the median of the observed data")
  )

  # The Transform Dose arguments of the simulation tools
  dose_options <- function(mw, mw_factor, weight_based = FALSE, model_duration = NULL, model_rate = NULL) {
    flag <- function(x) if (is.null(x) || (length(x) == 1 && is.na(x))) NULL else isTRUE(x)
    mvp_dose_options(weight_based = isTRUE(weight_based), mw = mw, mw_factor = mw_factor %||% 1e6,
                     model_duration = flag(model_duration), model_rate = flag(model_rate))
  }

  tools <- list()

  tools$templates <- ellmer::tool(
    function() mcp_table(mvp_templates()),
    name = "mvp_list_templates",
    description = paste("List MVPapp's (also called MVP) built-in model templates (id, name, description). Use an id",
                        "with mvp_load_model. (New to MVPapp? Read mvp_guide first.)")
  )

  # Instructions for the assistant to translate a model itself, with MVPapp's prompts
  translation_request <- function(model_file, ext_file, reason) {
    p <- mvp_translation_prompt(model_file, ext_file = ext_file, prompts_path = prompts_path)
    mcp_lines(
      paste0("TRANSLATION NEEDED. ", reason),
      paste0("Translate it to mrgsolve yourself, following MVPapp's translation instructions below. Then call ",
             "mvp_load_model with `code` = the mrgsolve code only, and `translated_from` = '", model_file, "'",
             if (!is.null(ext_file)) paste0(" and `ext_file` = '", ext_file, "'"), ". Do not show the user the code ",
             "unless they ask; tell them the model was translated and how it compares with the source."),
      "", "=== Translation instructions ===", p$system, "", "=== Task ===", p$user)
  }

  tools$translate <- ellmer::tool(
    function(target, attachment = NULL, model_file = NULL, ext_file = NULL, code = NULL, translated_from = NULL,
             file_name = NULL) {
      blank <- function(x) if (is.null(x) || !nzchar(x)) NULL else x
      attachment <- blank(attachment); model_file <- blank(model_file); ext_file <- blank(ext_file)
      code <- blank(code); translated_from <- blank(translated_from)
      target <- match.arg(target, c("nonmem", "rxode2"))
      label  <- target_label(target)
      if (is.null(code)) {
        if (is.null(attachment) && is.null(model_file)) {
          stop("Give `attachment` (a file attached to the conversation, or 'the description above' for a ",
               "description in the chat) or `model_file` (a path on the user's computer).", call. = FALSE)
        }
        p <- if (!is.null(model_file)) {
          mvp_translation_prompt(model_file, ext_file = ext_file, prompts_path = prompts_path, target = target)
        } else {
          mvp_translation_prompt(attachment = attachment, prompts_path = prompts_path, target = target)
        }
        return(mcp_lines(
          paste0("TRANSLATION TO ", label, ". Translate the model yourself, following MVPapp's ", label,
                 " translation instructions below (the app's own prompts). Then call mvp_translate again with ",
                 "target = '", target, "', `code` = the ", label, " code only, and `translated_from` = '",
                 model_file %||% attachment, "'. MVPapp checks the code and saves it as a file for the user."),
          "", "=== Translation instructions ===", p$system, "", "=== Task ===", p$user))
      }
      chk <- check_translation(code, target)
      if (!chk$ok) {
        return(mcp_lines(paste0("CHECK FAILED (", label, "): ", chk$errors, "."),
                         "Fix only what this points to and call mvp_translate again with the corrected `code`."))
      }
      src  <- tools::file_path_sans_ext(basename(translated_from %||% "model"))
      path <- mcp_output_path(output_dir, file_name, paste0(src, "_", target), target_ext(target))
      writeLines(code, path)
      mcp_lines(paste0(label, " code saved to ", path, "."), paste0("Checked: ", chk$checked, "."),
                paste("MVPapp simulates mrgsolve models only: to simulate this model in MVPapp, translate the same",
                      "source to mrgsolve with mvp_load_model. Tell the user the file, the parameter values you",
                      "used and where each came from."))
    },
    name = "mvp_translate",
    description = paste("Translate a model (a paper, a NONMEM control stream or a model description) to NONMEM or",
                        "rxode2 code with MVPapp's own translation instructions, and save it as a file (.ctl or .R)",
                        "for the user. Call it first without `code` to get the instructions, then with your `code`.",
                        "For mrgsolve code, the language MVPapp simulates with, use mvp_load_model instead."),
    arguments = list(
      target = ellmer::type_enum(c("nonmem", "rxode2"), "Language to translate to"),
      attachment = opt_t(paste("Name of a model file or paper attached to the conversation (e.g. 'Smith2021.pdf'),",
                               "or 'the description above' for a description in the chat")),
      model_file = opt_t("Path to a model file or paper on the user's computer"),
      ext_file = opt_t("NONMEM .ext file (final estimates), if not next to the control stream"),
      code = opt_t("Your translated code (second call)"),
      translated_from = opt_t("With `code`: the file's path or the attachment's name"),
      file_name = opt_t("File name for the saved code (default: <source>_nonmem.ctl or <source>_rxode2.R)"))
  )

  tools$load_model <- ellmer::tool(
    function(template = NULL, code = NULL, model_file = NULL, ext_file = NULL, params = NULL, translated_from = NULL,
             attachment = NULL) {
      blank <- function(x) if (is.null(x) || !nzchar(x)) NULL else x
      template <- blank(template); code <- blank(code); model_file <- blank(model_file)
      ext_file <- blank(ext_file); translated_from <- blank(translated_from); attachment <- blank(attachment)
      via <- NULL
      if (!is.null(attachment) && is.null(code) && is.null(template) && is.null(model_file)) {
        if (model_kind_from_name(attachment) == "mrgsolve") {
          return(mcp_lines(paste0("'", attachment, "' is mrgsolve code (.cpp): no translation is needed. ",
                                  "Call mvp_load_model with `code` = the file's full text, unchanged, ",
                                  "and `translated_from` = '", attachment, "'.")))
        }
        p <- mvp_translation_prompt(attachment = attachment, prompts_path = prompts_path)
        return(mcp_lines(
          paste0("TRANSLATION NEEDED. '", attachment, "' is attached to the conversation, so you read it yourself; ",
                 "MVPapp needs the model in mrgsolve."),
          paste0("Translate it to mrgsolve yourself, following MVPapp's translation instructions below. Then call ",
                 "mvp_load_model with `code` = the mrgsolve code only, and `translated_from` = '", attachment, "'. ",
                 "Do not show the user the code unless they ask; tell them the model was translated, and list the ",
                 "parameter values you took from the file (and where, e.g. 'Table 2') so they can check them."),
          "", "=== Translation instructions ===", p$system, "", "=== Task ===", p$user))
      }
      if (!is.null(model_file)) {
        model_file <- path.expand(model_file)
        m <- read_model_file(model_file)
        if (m$kind == "mrgsolve") {
          code <- m$code
        } else if (m$kind == "nonmem") {
          ext <- if (!isTRUE(m$embedded)) find_ext_file(model_file, ext_file)
                 else if (!is.null(ext_file)) path.expand(ext_file)
          if (!is.null(ext) && has_nonmem2mrgsolve() && !isTRUE(m$embedded)) {
            code <- translate_nonmem(model_file, ext)
            via <- paste0("nonmem2mrgsolve (final estimates from ", basename(ext), ")")
            translated_from <- model_file
            ext_file <- ext
          } else {
            return(translation_request(model_file, ext, paste0(
              basename(model_file), " is a NONMEM model; MVPapp needs it in mrgsolve. ",
              if (isTRUE(m$embedded)) {
                "The NONMEM code is inside a Word document, so translate it yourself."
              } else if (is.null(ext)) {
                "There is no .ext file next to it, so the automatic translation (nonmem2mrgsolve) cannot be used."
              } else {
                "The automatic translation needs the 'nonmem2mrgsolve' package, which is not installed."
              })))
          }
        } else {
          return(translation_request(model_file, NULL,
                                     paste0(basename(model_file), " describes a model in words or equations ",
                                            "(not mrgsolve code); MVPapp needs it in mrgsolve.")))
        }
      }
      warns <- character(0)
      mod <- withCallingHandlers(
        tryCatch(mvp_model(template = template, code = code, params = mcp_named_values(params, "params")),
                 mvp_compile_error = function(e) e),
        warning = function(w) {
          warns <<- c(warns, conditionMessage(w))
          invokeRestart("muffleWarning")
        })
      if (inherits(mod, "mvp_compile_error")) {
        state$failures <- (state$failures %||% 0) + 1
        if (state$failures > max_retries) {
          state$failures <- 0
          return(mcp_lines(paste0("The code still does not compile after ", max_retries, " fixes. Stop here: show the ",
                                  "user the compiler errors below and the code, and ask how to proceed."),
                           "", "Compiler errors:", mod$details))
        }
        fix <- mvp_translation_prompt(code = code %||% "", error = mod$details, prompts_path = prompts_path)
        return(mcp_lines(
          paste0("DID NOT COMPILE (fix ", state$failures, " of ", max_retries, "). Compiler errors:"), mod$details, "",
          paste0("Fix the code following the instructions below, then call mvp_load_model again ",
                 "with the corrected `code`",
                 if (!is.null(translated_from)) paste0(" and `translated_from` = '", translated_from, "'"), "."),
          "", "=== Fixing instructions ===", fix$system, "", fix$user))
      }
      state$failures <- 0
      id <- new_id("m")
      state$models[[id]] <- mod
      out <- paste0("Model ", id, " compiled",
                    if (!is.null(template)) paste0(" from template '", template, "'"),
                    if (!is.null(via)) paste0(", translated from ", basename(translated_from), " with ", via)
                    else if (!is.null(translated_from)) paste0(", translated from ", basename(translated_from)),
                    ".")
      if (length(warns)) {
        out <- c(out, paste0("mrgsolve warnings (check these): ", paste(unique(warns), collapse = "; ")))
      }
      if (!is.null(translated_from) || !is.null(model_file)) {
        src <- translated_from %||% model_file
        saved <- mcp_output_path(output_dir, NULL, paste0(tools::file_path_sans_ext(basename(src)), "_mrgsolve"), "cpp")
        writeLines(code, saved)
        out <- c(out, paste0("mrgsolve code saved to ", saved, "."))
      }
      out <- c(out, paste(utils::capture.output(print(mvp_params(mod))), collapse = "\n"))
      ext <- if (!is.null(translated_from)) find_ext_file(translated_from, ext_file)
      if (!is.null(ext)) {
        cmp <- compare_with_nonmem(mod, mvp_nonmem_estimates(ext))
        out <- c(out, paste0("NONMEM final estimates (", basename(ext), ") and the matching mrgsolve values:"),
                 mcp_table(cmp),
                 if (any(cmp$mrgsolve == "NOT FOUND"))
                   paste("Rows marked NOT FOUND have no mrgsolve value equal to the estimate. Check them (e.g. a",
                         "value on another scale, an SD instead of a variance, or a fixed value) and tell the user."))
      }
      mcp_lines(c(out, paste("Parameter names are case-sensitive. Report any parameter you set or assumed",
                             "(e.g. peripheral volume) to the user.")))
    },
    name = "mvp_load_model",
    description = paste("Load a model: a built-in template (see mvp_list_templates), mrgsolve code, or a model file",
                        "(.cpp / mrgsolve code, code saved from the MVPapp editor, a NONMEM control stream .ctl/.mod,",
                        "or a PDF/text describing a model). NONMEM models are translated automatically when possible;",
                        "otherwise the result holds MVPapp's translation instructions for you to follow. If the user",
                        "attached the model or paper to the conversation (no path on their computer), call it first",
                        "with `attachment` = the file's name to get MVPapp's translation instructions. If code does",
                        "not compile, the result holds the compiler errors and fixing instructions. On success it",
                        "returns the model id and its parameters, compartments, outputs, OMEGA and SIGMA (and, for",
                        "NONMEM models, a comparison with the final estimates). Map the user's names to the model's",
                        "(e.g. 'Vc' -> 'VC')."),
    arguments = list(template = opt_t("Template id, e.g. '2cmt'"),
                     code = opt_t("mrgsolve model code"),
                     model_file = opt_t("Path to a model file on the user's computer"),
                     ext_file = opt_t("NONMEM .ext file (final estimates), if not next to the control stream"),
                     params = name_value("Parameter values to set, e.g. 'VC = 10, CL = 3'"),
                     attachment = opt_t(paste("Name of a model file or paper attached to the conversation (e.g.",
                                              "'Smith2021.pdf'): returns MVPapp's translation instructions for it")),
                     translated_from = opt_t(paste("When `code` is your translation of a file: that file's path (or",
                                                   "the attachment's name)")))
  )

  tools$simulate <- ellmer::tool(
    function(model_id, doses = NULL, end = NULL, every = NULL, times = NULL, params = NULL, time_unit = "hours",
             population = NULL, omega = NULL, sigma = NULL, weight_based = FALSE, seed = 1000, var = NULL, mw = NULL,
             mw_factor = NULL, model_duration = NULL, model_rate = NULL) {
      om <- mcp_named_values(omega, "omega")
      sg <- mcp_named_values(sigma, "sigma")
      sim <- mvp_simulate(get_model(model_id),
                          dose         = mcp_doses(doses),
                          times        = mcp_times(end, every, times),
                          params       = mcp_named_values(params, "params"),
                          population   = mcp_population(population),
                          omega        = if (is.null(om)) NULL else unlist(om),
                          sigma        = if (is.null(sg)) NULL else unlist(sg),
                          dose_options = dose_options(mw, mw_factor, weight_based, model_duration, model_rate),
                          seed         = seed %||% 1000,
                          time_unit    = time_unit %||% "hours")
      id <- keep_result(sim)
      res <- with_warnings(mvp_exposures(sim, var, summarise = identical(sim$type, "population")))
      ex  <- res$value
      mcp_lines(paste0("Result ", id, ": ", utils::capture.output(print(sim))[1]),
                paste0(length(unique(sim$data$ID)), " subjects/runs, ", nrow(sim$data), " rows."),
                mcp_settings_text(sim),
                res$notes,
                paste0("Exposure metrics of ", ex$.varname[1], " over the whole simulation",
                       if (identical(sim$type, "population")) " (across subjects)" else "", ":"),
                mcp_table(ex[setdiff(names(ex), c(".varname", "USUBJID"))]),
                "Next: mvp_plot, mvp_exposures (time windows), mvp_bundle (reproducible R code), mvp_save_data.")
    },
    name = "mvp_simulate",
    description = paste("Simulate a model: a typical subject without variability, or, with `population`, a population",
                        "with between-subject and residual variability (covariates such as WT from the database",
                        "replace the model parameter of the same name). Returns a result id, the settings used and",
                        "exposure metrics. Tell the user every assumption you made for details they did not give",
                        "(dosing compartment/route, start of maintenance doses, parameters left at template values)."),
    arguments = c(sim_args, list(
      population = population_type("Population with variability. Omit for a typical subject."),
      omega = name_value(paste("OMEGA variances (diagonal) to change, e.g. 'ECL = 0.086' (30% CV: log(1 + 0.3^2));",
                               "this simulation only")),
      sigma = name_value(paste("SIGMA variances (diagonal) to change, e.g. 'PROP = 0.04' (20% proportional error:",
                               "0.2^2; an additive SD: its square); this simulation only")),
      seed = opt_n("Seed for the variability (default 1000)"),
      var = opt_t("Output for the exposure summary (default: the model's first output)")))
  )

  tools$sensitivity <- ellmer::tool(
    function(model_id, param, values, doses = NULL, end = NULL, every = NULL, times = NULL, params = NULL,
             time_unit = "hours", var = NULL, mw = NULL, mw_factor = NULL, weight_based = FALSE,
             model_duration = NULL, model_rate = NULL) {
      s <- mvp_sensitivity(get_model(model_id),
                           param        = param,
                           values       = as.numeric(mcp_vector(values)),
                           dose         = mcp_doses(doses),
                           times        = mcp_times(end, every, times),
                           params       = mcp_named_values(params, "params"),
                           dose_options = dose_options(mw, mw_factor, weight_based, model_duration, model_rate),
                           time_unit    = time_unit %||% "hours")
      id <- keep_result(s)
      res <- with_warnings(mvp_exposures(s, var))
      ex  <- res$value
      mcp_lines(paste0("Result ", id, ": ", param, " = ", paste(signif(s$settings$values, 4), collapse = ", ")),
                mcp_settings_text(s),
                res$notes,
                paste0("Exposure metrics of ", ex$.varname[1], " per value:"),
                mcp_table(ex[setdiff(names(ex), c(".varname", "USUBJID", "ID", ".param"))]))
    },
    name = "mvp_sensitivity",
    description = paste("Single-parameter sensitivity analysis: simulate a typical subject once for each value of one",
                        "parameter (usually min, mid, max)."),
    arguments = c(sim_args, list(param = t("Parameter to vary"),
                                 values = ellmer::type_array(n(), "Values of the parameter"),
                                 var = opt_t("Output for the exposure table")))
  )

  tools$batch <- ellmer::tool(
    function(model_id, doses = NULL, end = NULL, every = NULL, times = NULL, params = NULL, time_unit = "hours",
             include = NULL, exclude = NULL, lower = 0.5, upper = 1.5, gradient = TRUE, var = NULL, metric = "AUC",
             mw = NULL, mw_factor = NULL, weight_based = FALSE, model_duration = NULL, model_rate = NULL) {
      bt <- mvp_batch(get_model(model_id),
                      dose         = mcp_doses(doses),
                      times        = mcp_times(end, every, times),
                      params       = mcp_named_values(params, "params"),
                      include      = mcp_vector(include),
                      exclude      = mcp_vector(exclude),
                      lower        = lower %||% 0.5,
                      upper        = upper %||% 1.5,
                      gradient     = !isFALSE(gradient),
                      dose_options = dose_options(mw, mw_factor, weight_based, model_duration, model_rate),
                      time_unit    = time_unit %||% "hours")
      id <- keep_result(bt)
      res <- with_warnings(mvp_exposures(bt, var))
      ex  <- res$value
      ref <- ex[ex$.cat == "Reference", metric][1]
      tab <- ex[ex$.cat %in% c("Lower", "Upper"), c(".paramname", ".cat", metric)]
      tab$pct_change <- round(100 * (tab[[metric]] - ref) / ref, 1)
      mcp_lines(paste0("Result ", id, ": batch runs (each parameter x ", lower, " and x ", upper, ")."),
                paste0("Reference ", metric, " of ", ex$.varname[1], ": ", signif(ref, 4)),
                mcp_table(tab[order(-abs(tab$pct_change)), ]),
                res$notes,
                "Plot with mvp_plot (type 'tornado' or 'spider').")
    },
    name = "mvp_batch",
    description = paste("Batch sensitivity analysis (tornado/spider): set each parameter in turn to a lower and an",
                        "upper multiple of its value."),
    arguments = c(sim_args, list(
      include = ellmer::type_array(t(), "Parameters to vary (default all)", required = FALSE),
      exclude = ellmer::type_array(t(), "Parameters to leave out (e.g. covariate exponents)", required = FALSE),
      lower = opt_n("Lower multiplier (default 0.5)"), upper = opt_n("Upper multiplier (default 1.5)"),
      gradient = opt_b(paste("Run 3 values between the reference and each bound, for spider plots (default true;",
                             "false: bounds only, faster)")),
      var = opt_t("Output to summarise"),
      metric = ellmer::type_enum(c("AUC", "Cmax", "Cmin", "Cavg", "Clast"), "Metric for the summary (default AUC)",
                                 required = FALSE)))
  )

  tools$exposures <- ellmer::tool(
    function(result_id, var = NULL, start = NULL, end = NULL, summarise = TRUE) {
      x  <- get_result(result_id)
      res <- with_warnings(mvp_exposures(x, var, start = start, end = end, summarise = isTRUE(summarise)))
      ex  <- res$value
      # one row per subject: add the subjects' covariates (weight, age, ...) to relate exposure to them
      pop <- x$population
      if (!isTRUE(summarise) && is.data.frame(pop) && ncol(pop) > 1 && "ID" %in% names(ex)) {
        ex <- cbind(ex, pop[match(ex$ID, pop$ID), setdiff(names(pop), names(ex)), drop = FALSE])
        rownames(ex) <- NULL
      }
      mcp_lines(paste0("Exposure metrics of ", ex$.varname[1], " in [", start %||% "start", ", ", end %||% "end",
                       "] (times in model time units):"),
                mcp_table(ex[setdiff(names(ex), ".varname")]), res$notes)
    },
    name = "mvp_exposures",
    description = paste("Exposure metrics (Cmin, Cmax, Cavg, Clast, AUC, Tmax, Tmin) of a result in a time window,",
                        "e.g. the last dosing interval."),
    arguments = list(result_id = t("Result id, e.g. 's1'"), var = opt_t("Output (default: first output)"),
                     start = opt_n("Window start (model time units)"), end = opt_n("Window end"),
                     summarise = opt_b(paste("Population results: summary across subjects (default true); false gives",
                                             "one row per subject with the subject's covariates (WT, AGE, SEX, ...)")))
  )

  tools$plot <- ellmer::tool(
    function(result_id, var = NULL, log_y = FALSE, title = NULL, type = "tornado", metric = "AUC",
             display = "Percentage", window_start = NULL, window_end = NULL, interval_lower = 0.025,
             interval_upper = 0.975,
             individuals = FALSE, points = FALSE, target = NULL, target_time = NULL, data_file = NULL, data_y = "DV",
             data_filter = NULL, data_cmt = NULL, data_color = NULL, data_median = FALSE, data_median_by = NULL,
             file_name = NULL, width = 8, height = 5) {
      x <- get_result(result_id)
      window <- if (!is.null(window_start) || !is.null(window_end)) c(window_start %||% 0,
                                                                      window_end %||% max(x$data$TIME))
      p <- mvp_plot(x, var, log_y = isTRUE(log_y), title = title, type = type, metric = metric, display = display,
                    window = window, interval = c(interval_lower, interval_upper), individuals = isTRUE(individuals),
                    points = isTRUE(points),
                    target = target, target_time = target_time,
                    observed = observed_data(data_file, data_y, data_filter, data_cmt, data_color, data_median,
                                             data_median_by))
      save_plot(p, file_name, paste0(result_id, "_plot"), width, height)
    },
    name = "mvp_plot",
    description = paste("Plot a result as in the app and save it as a PNG: typical-subject profile, population median",
                        "and prediction interval (or individual profiles), sensitivity profiles, or tornado/spider",
                        "for batch results. Returns the image and the file path."),
    arguments = c(list(result_id = t("Result id"), var = opt_t("Output to plot (default: first output)"),
                     log_y = opt_b("Log y axis"), title = opt_t("Plot title"),
                     type = ellmer::type_enum(c("tornado", "spider"), "Batch results only", required = FALSE),
                     metric = ellmer::type_enum(c("AUC", "Cmax", "Cmin", "Cavg", "Clast", "Tmax", "Tmin"),
                                                "Batch results only", required = FALSE),
                     display = ellmer::type_enum(c("Percentage", "Ratio", "Value"), "Batch results only",
                                                 required = FALSE),
                     window_start = opt_n(paste("Time window start (model time units): the x range shown",
                                                "(typical/population), the shaded area (sensitivity) or the metric",
                                                "window (batch)")),
                     window_end = opt_n("Time window end"),
                     interval_lower = opt_n("Population: lower quantile (default 0.025)"),
                     interval_upper = opt_n("Population: upper quantile (default 0.975)"),
                     individuals = opt_b("Population: individual profiles instead of the interval"),
                     points = opt_b(paste("Show the sampling times as points (use with sparse or custom sampling: the",
                                          "lines between distant samples are not simulated)")),
                     target = opt_n("Draw a target value as a dashed line (see mvp_target for % above it)"),
                     target_time = opt_n("Draw a time (model time units) as a dashed vertical line")),
      obs_args,
      list(data_color = opt_t("Typical subject: colour the observed data by this column, e.g. 'DOSE'"),
           data_median_by = opt_t("Typical subject: one median line per value of this column, e.g. 'DOSE'"),
           file_name = opt_t("File name (saved in the output folder)"),
           width = opt_n("Width in inches (default 8)"), height = opt_n("Height in inches (default 5)")))
  )

  tools$save_data <- ellmer::tool(
    function(result_id, file_name = NULL) {
      x <- get_result(result_id)
      path <- mcp_output_path(output_dir, file_name, paste0(result_id, "_data"), "csv")
      data.table::fwrite(x$data, path)
      paste0("Saved ", nrow(x$data), " rows x ", ncol(x$data), " columns to ", path)
    },
    name = "mvp_save_data",
    description = "Save a result's simulated data as a CSV file (observation records).",
    arguments = list(result_id = t("Result id"), file_name = opt_t("File name"))
  )

  tools$bundle <- ellmer::tool(
    function(result_id = NULL, result_ids = NULL, names = NULL, var = NULL, start = NULL, end = NULL,
             target = NULL, at = NULL, file_name = NULL) {
      ids <- unique(c(result_id, unlist(mcp_vector(result_ids))))
      if (!length(ids)) stop("Give `result_id` (one simulation) or `result_ids` (a comparison).", call. = FALSE)
      if (length(ids) == 1) {
        path <- mcp_output_path(output_dir, file_name, paste0(ids, "_bundle"), "zip")
        mvp_bundle(get_result(ids), path)
        return(paste0("Reproducible bundle saved to ", path, ". It holds model.cpp, simulation.R (a standalone ",
                      "mrgsolve script with all settings), the covariates (population runs) and a README. ",
                      "Population results match the bundle to 5 significant digits ",
                      "(MVPapp rounds population output on purpose)."))
      }
      sims <- lapply(ids, get_result)
      labels <- unlist(mcp_vector(names))
      names(sims) <- if (length(labels) == length(ids)) labels else ids
      path <- mcp_output_path(output_dir, file_name, paste0("compare_", paste(ids, collapse = "_"), "_bundle"), "zip")
      mvp_bundle(sims, path, var = var, start = start, end = end, target = target,
                 at = if (length(at)) as.numeric(unlist(at)))
      paste0("Comparison bundle saved to ", path, ": one folder per simulation (", paste(names(sims), collapse = ", "),
             "), each with its standalone model.cpp and simulation.R, and compare.R, which runs them and redraws the ",
             "comparison (profiles, exposure table", if (!is.null(target)) ", % above the target" else "",
             "). The README says what differs between the simulations.")
    },
    name = "mvp_bundle",
    description = paste("Write the reproducible bundle (.zip with standalone R code) of a simulation, or of several",
                        "simulations that were compared (one bundle with a folder each and a compare.R that redraws",
                        "the comparison). For a comparison, give all its result_ids, the same names, and the",
                        "comparison settings you used (var, start/end window, target and at)."),
    arguments = list(result_id = opt_t("Result id of one mvp_simulate result"),
                     result_ids = ellmer::type_array(t(), "Several result ids, for a comparison bundle",
                                                     required = FALSE),
                     names = ellmer::type_array(t(), "Labels for result_ids, e.g. ['200 mg QD', '100 mg BID']",
                                                required = FALSE),
                     var = opt_t("Comparison: output to compare (default: first output)"),
                     start = opt_n("Comparison: exposure window start (model time units)"), end = opt_n("Window end"),
                     target = opt_n("Comparison: target value"),
                     at = ellmer::type_array(n(), paste("Comparison: times to count subjects above the target",
                                                        "(default: last time)"), required = FALSE),
                     file_name = opt_t("File name"))
  )

  tools$nca <- ellmer::tool(
    function(data_file, subject = "ID", time = "TIME", conc = "DV", dose = "AMT", keys = NULL,
             route = "Extravascular", dur = 0, down = "Linear", report = FALSE, filter = NULL) {
      d <- read_data(data_file, filter)
      report_path <- if (isTRUE(report)) mcp_output_path(output_dir, NULL, "nca_report", "pdf")
      res <- mvp_nca(d, subject = subject, time = time, conc = conc, dose = dose, keys = keys, route = route,
                     dur = dur, down = down, report = report_path)
      csv <- mcp_output_path(output_dir, NULL, "nca_results", "csv")
      data.table::fwrite(res, csv)
      key_cols <- intersect(c(subject, keys, "CMAX", "TMAX", "AUCLST", "AUCIFO", "LAMZHL", "CLFO", "CLO", "VZFO",
                              "VZO"), names(res))
      mcp_lines(paste0("NCA of ", nrow(res), " profiles. All parameters saved to ", csv,
                       if (!is.null(report_path)) paste0("; PDF report: ", report_path), "."),
                mcp_table(res[key_cols]))
    },
    name = "mvp_nca",
    description = paste("Non-compartmental analysis of a dataset (CSV file, one row per record) with the app's NCA",
                        "(NonCompart). The file is read as on the app's Data Input page (upper-case column names, BLQ",
                        "rows removed)."),
    arguments = list(data_file = t("Path of a CSV file"), filter = opt_t(paste("Filter the dataset,", filter_help)),
                     subject = opt_t("Subject column (default ID)"),
                     time = opt_t("Time column (default TIME)"), conc = opt_t("Concentration column (default DV)"),
                     dose = opt_t("Dose column (default AMT)"),
                     keys = opt_t("Extra grouping column, e.g. a period or dose group"),
                     route = ellmer::type_enum(c("Extravascular", "Bolus", "Infusion"), "Route (default Extravascular)",
                                               required = FALSE),
                     dur = opt_n("Infusion duration"),
                     down = ellmer::type_enum(c("Linear", "Log"), "AUC method (default Linear)", required = FALSE),
                     report = opt_b("Also write the PDF report"))
  )

  tools$plot_dataset <- ellmer::tool(
    function(data_file, x = NULL, y = NULL, kind = "general", color = NULL, facet = NULL, median_line = FALSE,
             boxplot = FALSE, log_y = FALSE, page = 1, nrow = 4, ncol = 4, dose = NULL, all_pages = FALSE,
             columns = NULL, binwidth = 5, filter = NULL, cmt = NULL, file_name = NULL) {
      d <- read_data(data_file, filter)
      need_xy <- function() if (is.null(x) || is.null(y)) stop("Give `x` and `y` for a ", kind, " plot.", call. = FALSE)
      if (kind %in% c("correlation", "histogram")) {
        cols <- unlist(mcp_vector(columns))
        if (!length(cols)) stop("Give `columns` for a ", kind, " plot.", call. = FALSE)
        p <- if (kind == "correlation") mvp_corr_plot(d, cols, color = color)
             else mvp_hist_plot(d, cols, binwidth = binwidth %||% 5)
      } else if (identical(kind, "individual")) {
        need_xy()
        if (isTRUE(all_pages)) {
          path <- mcp_output_path(output_dir, file_name, "individual_plots", "pdf")
          mvp_ind_plot(d, x, y, nrow = nrow, ncol = ncol, color = color, dose = dose, log_y = isTRUE(log_y),
                       file = path)
          return(paste0("All pages saved to ", path))
        }
        p <- mvp_ind_plot(d, x, y, page = page, nrow = nrow, ncol = ncol, color = color, dose = dose,
                          log_y = isTRUE(log_y))
      } else {
        need_xy()
        p <- mvp_data_plot(d, x, y, color = color, facet = facet, median_line = isTRUE(median_line),
                           boxplot = isTRUE(boxplot), log_y = isTRUE(log_y), cmt = cmt)
      }
      path <- mcp_output_path(output_dir, file_name, paste0(kind, "_plot"), "png")
      ggplot2::ggsave(path, p, width = 9, height = 6, dpi = 150)
      list(ellmer::ContentText(paste0("Plot saved to ", path)), ellmer::content_image_file(path, resize = "none"))
    },
    name = "mvp_plot_dataset",
    description = paste("Plot a dataset (CSV file) as on the app's Data Exploration page: a general plot of y vs x,",
                        "individual plots per subject, a correlation (pairs) plot or histograms of covariates (one",
                        "row per subject). The file is read as on the app's Data Input page (upper-case column names,",
                        "BLQ rows removed)."),
    arguments = list(data_file = t("Path of a CSV file with an ID column"),
                     kind = ellmer::type_enum(c("general", "individual", "correlation", "histogram"),
                                              "Plot kind (default general)", required = FALSE),
                     x = opt_t("General/individual: X column"), y = opt_t("General/individual: Y column"),
                     columns = ellmer::type_array(t(),
                                                  "Correlation/histogram: columns to plot, e.g. ['WT', 'AGE', 'CRCL']",
                                                  required = FALSE),
                     binwidth = opt_n("Histogram: bar width (default 5)"),
                     filter = opt_t(paste("Filter the dataset,", filter_help)),
                     cmt = opt_n("General plot: only rows with this CMT"),
                     color = opt_t(paste("Column to colour by",
                                         "(general, individual,",
                                         "correlation)")), facet = opt_t("General plot: column to facet by"),
                     median_line = opt_b("General plot: add a median line"), boxplot = opt_b("General plot: box plots"),
                     log_y = opt_b("Log y axis"), page = opt_n("Individual plots: page"),
                     nrow = opt_n("Individual plots: rows per page"),
                     ncol = opt_n("Individual plots: columns per page"),
                     dose = opt_t("Individual plots: dose column for dose bars (needs EVID)"),
                     all_pages = opt_b("Individual plots: write all pages to a PDF"),
                     file_name = opt_t("File name"))
  )

  tools$compare <- ellmer::tool(
    function(result_ids, names = NULL, type = "profile", var = NULL, metric = "AUC", start = NULL, end = NULL,
             target = NULL, target_time = NULL, log_y = FALSE, window_start = NULL, window_end = NULL, data_file = NULL,
             data_y = "DV", data_filter = NULL, data_cmt = NULL, data_median = FALSE, title = NULL, file_name = NULL) {
      sims <- get_results(result_ids, names)
      if (identical(type, "table")) {
        res <- with_warnings(mvp_compare(sims, var = mcp_vector(var), type = "table", start = start, end = end))
        return(mcp_lines(paste0("Exposure metrics in [", start %||% "start", ", ", end %||% "end", "]:"),
                         mcp_table(res$value, 60), res$notes))
      }
      window <- if (!is.null(window_start) || !is.null(window_end)) {
        c(window_start %||% 0, window_end %||% max(sims[[1]]$data$TIME))
      }
      p <- mvp_compare(sims,
                       var         = mcp_vector(var),
                       type        = type,
                       metric      = metric,
                       start       = start,
                       end         = end,
                       target      = target,
                       target_time = target_time,
                       log_y       = isTRUE(log_y),
                       window      = window,
                       title       = title,
                       observed    = observed_data(data_file, data_y, data_filter, data_cmt, data_median = data_median))
      save_plot(p, file_name, paste0("compare_", type, "_", paste(mcp_vector(result_ids), collapse = "_")))
    },
    name = "mvp_compare",
    description = paste("Compare two or more mvp_simulate results (doses, regimens, populations or models), as the",
                        "app's Model 1 vs Model 2: profiles in one plot, box plots of an exposure metric, or a table",
                        "of metrics."),
    arguments = c(list(result_ids = ellmer::type_array(t(), "Result ids to compare, e.g. ['s1', 's2']"),
                     names = ellmer::type_array(t(), "Names in the legend, one per result, e.g. ['50 mg', '100 mg']",
                                                required = FALSE),
                     type = ellmer::type_enum(c("profile", "exposure", "table"),
                                              "profile plot (default), exposure box plots, or a table",
                                              required = FALSE),
                     var = opt_t("Output (default: each model's first output)"),
                     metric = ellmer::type_enum(c("AUC", "Cmax", "Cmin", "Cavg", "Clast", "Tmax", "Tmin"),
                                                "Exposure box plots: metric", required = FALSE),
                     start = opt_n("Exposure metric window start (model time units)"), end = opt_n("Window end"),
                     target = opt_n("Profile plot: target value as a dashed line"),
                     target_time = opt_n(paste("Profile plot: a time drawn as a",
                                               "dashed vertical line")), log_y = opt_b("Log y axis"),
                     window_start = opt_n("Profile plot: x range shown, start"), window_end = opt_n("x range end"),
                     title = opt_t("Plot title"), file_name = opt_t("File name")),
      obs_args)
  )

  tools$target <- ellmer::tool(
    function(result_ids, target, var = NULL, at = NULL, metric = NULL, start = NULL, end = NULL, above = TRUE) {
      sims <- get_results(result_ids)
      res <- with_warnings(
        mvp_target(sims, target = target, var = var, at = if (length(at)) as.numeric(mcp_vector(at)),
                   metric = metric, start = start, end = end, above = !isFALSE(above)))
      mcp_lines(paste0("Subjects ", if (isFALSE(above)) "below" else "above", " the target of ", target, ":"),
                mcp_table(res$value, 60), res$notes)
    },
    name = "mvp_target",
    description = paste("Target attainment, as the app's Threshold Calculations: the % of subjects above (or below) a",
                        "target value at given times (e.g. troughs), or for an exposure metric in a time window (e.g.",
                        "Cmin in the last dosing interval). Give `at` or `metric`."),
    arguments = list(result_ids = ellmer::type_array(t(), "Result ids, e.g. ['s1'] or ['s1', 's2'] to compare"),
                     target = n("Target value, in the output's units"), var = opt_t("Output (default: first output)"),
                     at = ellmer::type_array(n(), "Times (model time units, must be sampling times)", required = FALSE),
                     metric = ellmer::type_enum(c("Cmin", "Cmax", "Cavg", "AUC", "Clast"),
                                                "Instead of `at`: exposure metric", required = FALSE),
                     start = opt_n("Metric window start"), end = opt_n("Metric window end"),
                     above = opt_b("Count subjects above the target (default true); false counts subjects below"))
  )

  tools$open_in_app <- ellmer::tool(
    function(result_id, result_id_2 = NULL, data_file = NULL, data_y = "DV", data_filter = NULL, data_cmt = NULL,
             target = NULL, target_time = NULL) {
      x  <- get_result(result_id)
      x2 <- if (!is.null(result_id_2) && nzchar(result_id_2)) get_result(result_id_2)
      notes <- character(0)
      url <- withCallingHandlers(
        mvp_open_in_app(x, x2 = x2, observed = observed_data(data_file, data_y, data_filter, data_cmt), target = target,
                        target_time = target_time, background = TRUE),
        message = function(m) { notes <<- c(notes, trimws(conditionMessage(m))); invokeRestart("muffleMessage") },
        warning = function(w) { notes <<- c(notes, conditionMessage(w)); invokeRestart("muffleWarning") })
      loaded <- paste0(result_id, if (!is.null(x2)) paste0(" as Model 1 and ", result_id_2, " as Model 2") else
        " loaded")
      if (isTRUE(attr(url, "started"))) {
        notes <- notes[!grepl("^MVPapp is running at", notes)]
        mcp_lines(paste0("MVPapp is running at ", url, " and opens in the user's browser, with ", loaded,
                         ". Compiling the model takes a few more seconds."), notes)
      } else {
        mcp_lines(paste0("PROBLEM: MVPapp did not answer at ", url, " (with ", loaded, "). Tell the user; the ",
                         "details are below. The R code bundle (mvp_bundle) is another way to continue."), notes)
      }
    },
    name = "mvp_open_in_app",
    description = paste("Open the MVPapp Shiny app in the user's browser with a result already loaded (model,",
                        "parameters, dosing, sampling, population settings, optional observed data), so the user can",
                        "carry on by hand. A second result becomes Model 2."),
    arguments = list(result_id = t("Result id of an mvp_simulate result (Model 1)"),
                     result_id_2 = opt_t("Optional second result (Model 2)"),
                     data_file = opt_t(paste("Optional CSV of observed data to load in the app (columns ID, TIME and",
                                             "data_y)")),
                     data_y = obs_args$data_y, data_filter = obs_args$data_filter, data_cmt = obs_args$data_cmt,
                     target = opt_n("Target value for the app's threshold calculations (Variability page)"),
                     target_time = opt_n("Time for the threshold calculations (a sampling time)"))
  )

  tools$fetch_paper <- ellmer::tool(
    function(source, max_chars = 60000) {
      id <- gsub("[^A-Za-z0-9._-]+", "_", sub("^https?://", "", source))
      dir <- file.path(output_dir, "papers", substr(id, 1, 60))
      paper <- mvp_fetch_paper(source, dir = dir)
      f <- paper$files
      models <- f[f$kind %in% c("NONMEM model", "mrgsolve model"), , drop = FALSE]
      has_text <- !is.na(paper$text)
      txt <- if (has_text) paper$text else ""
      cut <- has_text && nchar(txt) > max_chars
      if (cut) txt <- substr(txt, 1, max_chars)
      mcp_lines(
        paste0("Paper: ", if (is.na(paper$title)) source else paper$title,
               if (!is.na(paper$doi)) paste0(" (DOI ", paper$doi, ")"),
               if (!is.na(paper$pmcid)) paste0(", ", paper$pmcid),
               if (isTRUE(paper$open_access)) ", open access" else ""),
        paste0("Saved in ", paper$dir),
        if (nrow(f)) c("Files:", mcp_table(f[c("file", "kind", "size_kb", "path")], 100)) else "Files: none found.",
        if (length(paper$notes)) c("Notes:", paste("-", paper$notes)),
        "",
        "Next steps (see mvp_guide(topic = \"publications\")):",
        if (nrow(models)) {
          paste0("1. Model: load the final model's file with mvp_load_model(model_file = <its path>)",
                 if (any(f$kind == "NONMEM estimates (.ext)")) " and, for NONMEM, ext_file = <the matching .ext path>",
                 ". If there are several, pick the final model (say which).")
        } else if (has_text) {
          paste0("1. Model: no model code file was found, so the model is in the paper text below (or in a document ",
                 "listed above). Call mvp_load_model(model_file = '", paper$text_file, "') or, for a document file, ",
                 "model_file = <its path>, and translate the final model.")
        } else {
          paste("1. Model: nothing usable was downloaded. If you can read web pages yourself, read the open-access",
                "paper (its Europe PMC, PubMed Central or publisher page) and translate the final model from it as",
                "for an attachment; ask the user for supplementary model files (NONMEM code, .ext) by name.",
                "Otherwise ask the user for the paper (PDF) and its supplementary files (attach them or give their",
                "location).")
        },
        paste("2. Dosing, population, duration and sampling: take the defaults from the study design in the text",
              "below, and say where each came from."),
        if (has_text) c("", paste0("=== Paper text", if (cut) paste0(" (first ", max_chars,
                                                                     " characters; full text in ", paper$text_file,
                                                                     ")"),
                                   " ==="), txt))
    },
    name = "mvp_fetch_paper",
    description = paste("Get a pharmacometrics model from a publication: give a DOI, a PubMed Central id (PMC...), a",
                        "PubMed id, or a link to the article or to a model file. Downloads (on the user's computer)",
                        "the paper's text and its supplementary files (open-access papers via Europe PMC; otherwise",
                        "the publisher's PDF if the computer has access), unpacks them, lists the model files found",
                        "(NONMEM control streams and .ext estimates, mrgsolve code, Word/PDF documents), and returns",
                        "the paper text so you can take the study's dosing, population and sampling times as",
                        "defaults. Use it whenever the user gives a link or DOI for a model, then load the model with",
                        "mvp_load_model."),
    arguments = list(source = t("DOI, PMC id, PubMed id, or link to the article or a model file"),
                     max_chars = opt_n("Most characters of paper text to return (default 60000)"))
  )

  tools$prepare_data <- ellmer::tool(
    function(data_file, filter = NULL, remove_dosing = FALSE, remove_blq = TRUE, cfb = TRUE, one_per_subject = FALSE,
             file_name = NULL) {
      d <- filter_by_text(mvp_data(data_file, remove_dosing = isTRUE(remove_dosing), remove_blq = !isFALSE(remove_blq),
                                   cfb = !isFALSE(cfb), one_per_subject = isTRUE(one_per_subject)), filter)
      if (!nrow(d)) {
        stop("No rows left", if (!is.null(filter)) paste0(" after the filter '", filter, "'"), ".", call. = FALSE)
      }
      path <- mcp_output_path(output_dir, file_name, sub("\\.[^.]*$", "", basename(data_file)), "csv")
      if (normalizePath(path, mustWork = FALSE) == normalizePath(path.expand(data_file), mustWork = FALSE)) {
        stop("Give a `file_name` different from the original file.", call. = FALSE)
      }
      data.table::fwrite(d, path)
      n_id <- if ("ID" %in% names(d)) length(unique(d$ID)) else NA
      mcp_lines(paste0("Prepared dataset saved to ", path, ": ", nrow(d), " rows",
                       if (!is.na(n_id)) paste0(", ", n_id, " subjects"), "."),
                paste0("Columns: ", paste(names(d), collapse = ", ")),
                "First rows:", mcp_table(utils::head(d, 6)),
                "Use this file in the other tools (data_file).")
    },
    name = "mvp_prepare_data",
    description = paste("Prepare a dataset as on the app's Data Input page and save it as a CSV: upper-case column",
                        "names, ID/TIME/CMT columns created if missing (e.g. from USUBJID, TAFD), BLQ rows removed,",
                        "change from baseline columns (DV_CFB, DV_CFBPCT), and optional filters. Returns the new file",
                        "and its columns. Other tools read data files the same way, so use this when you need a",
                        "filtered file or want to see the columns."),
    arguments = list(data_file = t("Path of a CSV (or tab-delimited .txt) file"),
                     filter = opt_t(paste("Filter,", filter_help)),
                     remove_dosing = opt_b("Remove dosing rows (EVID >= 1; default false)"),
                     remove_blq = opt_b("Remove BLQ rows (BLQ >= 1; default true)"),
                     cfb = opt_b("Add change from baseline columns (default true)"),
                     one_per_subject = opt_b("Keep one row per ID"),
                     file_name = opt_t("File name for the prepared dataset"))
  )

  tools$data_summary <- ellmer::tool(
    function(data_file, columns = NULL, filter = NULL) {
      d <- read_data(data_file, filter)
      tab <- mvp_data_summary(d, columns = if (length(columns)) unlist(mcp_vector(columns)))
      mcp_lines(paste0("Summary statistics (one row per subject, ", length(unique(d$ID)), " subjects):"),
                mcp_table(tab, 100))
    },
    name = "mvp_data_summary",
    description = paste("Summary statistics of a dataset (CSV file), as the app's Data Exploration page: one row per",
                        "subject, then min, percentiles, median, mean, max, CV% and geometric mean of each numeric",
                        "column."),
    arguments = list(data_file = t("Path of a CSV file with an ID column"),
                     columns = ellmer::type_array(t(), "Columns to summarise (default all numeric columns)",
                                                  required = FALSE),
                     filter = opt_t(paste("Filter,", filter_help)))
  )

  tools$population <- ellmer::tool(
    function(result_id = NULL, population = NULL, save_csv = NULL, plot = FALSE, var = NULL, by_sex = TRUE,
             file_name = NULL, csv_file_name = NULL) {
      if (is.null(result_id) == is.null(population)) {
        stop("Give either `result_id` (the population of a simulation) or `population` (a new population).",
             call. = FALSE)
      }
      if (!is.null(population)) {
        x <- mcp_population(population) %||% mvp_population()
        info <- attr(x, "mvp_population")
        label <- paste0("New population: ", nrow(x), " subjects, database ", info$db,
                        if (info$db != "None") paste0(", ages ", info$age[1], "-", info$age[2], " years"),
                        ", seed ", info$seed)
        stem <- paste0("population_", nrow(x))
        save <- !isFALSE(save_csv)
      } else {
        x <- get_result(result_id)
        label <- paste0("Population of ", result_id)
        stem <- paste0(result_id, "_population")
        save <- isTRUE(save_csv)
      }
      pop <- population_of(x)
      tab <- if (ncol(pop) > 1) {
        c("Summary statistics (as the app's Variability page):",
          mcp_table(mvp_population_summary(x, by_sex = !isFALSE(by_sex)), 100))
      } else {
        "No covariates (no database or custom covariates): only subject IDs."
      }
      csv <- NULL
      if (save) {
        csv <- mcp_output_path(output_dir, csv_file_name, stem, "csv")
        utils::write.csv(as.data.frame(pop), csv, row.names = FALSE)
      }
      txt <- mcp_lines(paste0(label, "; columns: ", paste(names(pop), collapse = ", "), "."), tab,
                       if (!is.null(csv)) paste0("Saved as CSV (one row per subject): ", csv,
                                                 if (!is.null(population)) paste0(
                                                   ". To simulate the same subjects, give mvp_simulate the same ",
                                                   "`population` (same seed), or this CSV as its `data_file` with the ",
                                                   "same `n` and `data_columns` (each row used once).")))
      if (!isTRUE(plot) && is.null(var)) return(txt)
      p <- mvp_population_plot(x, var = var)
      path <- mcp_output_path(output_dir, file_name, paste0(stem, if (!is.null(var)) paste0("_", var)), "png")
      ggplot2::ggsave(path, p, width = if (is.null(var)) 12 else 7, height = if (is.null(var)) 6 else 5, dpi = 150)
      list(ellmer::ContentText(paste0(txt, "\nPlot saved to ", path)),
           ellmer::content_image_file(path, resize = "none"))
    },
    name = "mvp_population",
    description = paste("Virtual populations, as the app's Variability page. With `population`: sample a new",
                        "population (no simulation needed) and save it as a CSV, one row per subject (ID, SEX, AGE,",
                        "WT, HT, BMI, BSA and custom covariates). With `result_id`: the population of a simulation.",
                        "Returns summary statistics of the covariates (all subjects, males, females) and, optionally,",
                        "a plot of age and weight by sex or of one covariate's distribution (median and 95% range)."),
    arguments = list(result_id = opt_t("Result id of a population simulation"),
                     population = population_type(paste("A new population to sample (same fields as in",
                                                        "mvp_simulate), instead of `result_id`")),
                     save_csv = opt_b(paste("Save the population as a CSV (default: true for a new population, false",
                                            "for a result)")),
                     plot = opt_b("Also plot age and weight by sex (database populations)"),
                     var = opt_t("Plot this covariate's distribution instead, e.g. 'CRCL'"),
                     by_sex = opt_b("Summarise males and females separately too (default true)"),
                     file_name = opt_t("File name of the plot"),
                     csv_file_name = opt_t("File name of the CSV"))
  )

  tools$guide <- ellmer::tool(
    function(topic = "guide") guide_text(topic %||% "guide"),
    name = "mvp_guide",
    description = paste0("MVPapp's (also called MVP; version ", mvp_version(), " here) guide for assistants: how ",
                         "to turn a request into these tools, what to check and which assumptions to state. Read it ",
                         "once before your first simulation if you have not seen it."),
    arguments = list(topic = ellmer::type_enum(c("guide", "publications"),
                                               paste("'guide' (default): the guide and the tools' reference;",
                                                     "'publications': models from papers (links, DOIs)"),
                                               required = FALSE))
  )

  unname(tools)
}

# The assistant guide for the MCP tools: SKILL.md with the MCP reference, or one topic
guide_text <- function(topic = "guide") {
  read <- function(f) paste(readLines(system.file("ai", f, package = "MVPapp"), warn = FALSE), collapse = "\n")
  switch(topic,
         guide        = paste(read("SKILL.md"), read("references/mcp-tools.md"),
                              paste0("These tools run MVPapp ", mvp_version(), "."), sep = "\n\n"),
         publications = read("references/publications.md"),
         stop("`topic` must be 'guide' or 'publications'.", call. = FALSE))
}

#' @rdname mvp_mcp_tools
#' @export
mvp_mcp_server <- function(output_dir = file.path(tempdir(), "mvp-mcp"), prompts_path = NULL, max_retries = 3, ...) {
  rlang::check_installed(c("mcptools", "ellmer", if (.Platform$OS.type == "windows") "callr"),
                         reason = "to run the MCP server.")
  args <- list(tools = mvp_mcp_tools(output_dir, prompts_path = prompts_path, max_retries = max_retries), ...)
  # serve only MVPapp's tools (older mcptools versions have no `session_tools`)
  if ("session_tools" %in% names(formals(mcptools::mcp_server)) && is.null(args$session_tools)) {
    args$session_tools <- FALSE
  }
  mcp_server_session()
  helper_start()   # before the server starts reading its input (see helper_start())
  on.exit(helper_stop(), add = TRUE)
  do.call(mcptools::mcp_server, args)
}

# The server's input is a pipe that mcptools reads in a background thread. On Windows, asking anything
# about that pipe while the read waits blocks, e.g. isatty(stdin()), which cli calls to size a warning
# when it believes it runs in RStudio's console (RSTUDIO=1, inherited when Claude Code is started from
# RStudio's terminal): a plot whose log scale met a zero then never finished (#95). The server is not an
# RStudio console, so say so, and fix cli's width and colours so that cli never asks.
mcp_server_session <- function() {
  Sys.unsetenv(c("RSTUDIO", "RSTUDIO_SESSION_PID", "RSTUDIO_TERM", "RSTUDIO_CHILD_PROCESS_PANE"))
  options(cli.width = 80, cli.num_colors = 1, cli.hyperlink = FALSE, cli.dynamic = FALSE)
  invisible(NULL)
}

#-------------------------------------------------------------------------------
# A helper R session for starting other programs (Windows)
#-------------------------------------------------------------------------------
# On Windows, a program started from inside the MCP server hangs, or fails without any output: mcptools
# reads the server's input in a background thread, and while that read is waiting, Windows cannot hand the
# input on to a new process. Compiling a model starts the compiler, so every model load hung there. The
# server therefore starts a helper R session before it begins reading, and anything that starts another
# program (compiling a model, opening the app, checking rxode2 code) runs in that session (#95).

helper_start <- function() {
  if (.Platform$OS.type != "windows" || !requireNamespace("callr", quietly = TRUE)) return(invisible(FALSE))
  .mvp_state$helper <- tryCatch(callr::r_session$new(wait = TRUE), error = function(e) NULL)
  invisible(!is.null(.mvp_state$helper))
}

# Close the helper session (Windows), when the server stops
helper_stop <- function() {
  if (!is.null(.mvp_state$helper)) try(.mvp_state$helper$close(), silent = TRUE)
  .mvp_state$helper <- NULL
}

# fun(args) in the helper session when there is one, else here. `fun` must be self-contained (callr runs it
# with the global environment): only base R and pkg::fun() calls.
in_helper <- function(fun, args = list()) {
  helper <- .mvp_state$helper
  if (is.null(helper)) return(do.call(fun, args))
  if (!helper$is_alive()) {
    stop("MVPapp's helper R session has stopped, so this tool cannot run. Restart the assistant app.",
         call. = FALSE)
  }
  helper$run(fun, args)
}

#' Set up MVPapp's MCP server in Claude
#'
#' Gives the settings that connect Claude Desktop or Claude Code to MVPapp's
#' MCP server, with the full path of this computer's `Rscript`, can add them
#' to Claude Desktop's configuration file for you, and can test them.
#'
#' @param output_dir Folder for the files the tools write (plots, data,
#'   bundles). Default: `MVP-outputs` in your home folder (on Windows, the
#'   user folder, e.g. `C:/Users/you/MVP-outputs`, not Documents). Written as a
#'   full path; created when the server writes its first file.
#' @param install If `TRUE`, add (or update) the `mvpapp` server in Claude
#'   Desktop's configuration file, keeping its other settings (the previous
#'   file is kept with `.bak` added to its name). Quit Claude Desktop
#'   completely before, and open it again afterwards: while it runs, it can
#'   overwrite the file. Needs the 'jsonlite' package.
#' @param config_file Claude Desktop's configuration file (default: its usual
#'   place on Windows and macOS; on Windows the first that exists of
#'   `%LOCALAPPDATA%/Claude-Data/*/`, the Microsoft Store package's folder and
#'   `%APPDATA%/Claude/`).
#' @param test If `TRUE`, start the server as Claude would (same command and
#'   settings, in a new R process), check that it answers and that it can
#'   compile a model. Reports success, or what went wrong, e.g. a missing
#'   package or no working C++ compiler. Takes up to a minute.
#'
#' @details The server is started with `Rscript --no-init-file`, so that
#'   anything your `.Rprofile` prints cannot break the connection, and with
#'   `R_LIBS` set to this session's package libraries, so that it finds MVPapp
#'   and the 'mcptools' and 'ellmer' packages even where they were set up by
#'   `.Rprofile`, RStudio or renv.
#'
#'   For Claude Desktop chats, quit Claude Desktop completely (from the system
#'   tray on Windows, Claude > Quit on macOS), run
#'   `mvp_mcp_config(install = TRUE, test = TRUE)` and open Claude Desktop
#'   again. If Claude Desktop reads another settings file (Edit config in its
#'   Settings > Desktop app > Extensions, or Settings > Developer in some
#'   versions, shows it), give that file as `config_file`. For Claude Code,
#'   run the printed `claude mcp add` command in a terminal. The path to
#'   `Rscript` can include R's version (on Windows, and with Homebrew on
#'   macOS): after upgrading R, run this function again.
#'
#'   With `install = TRUE`, the settings file is first copied to a new backup
#'   next to it (`.bak`, then `.bak2`, ...). A file that is not valid JSON is
#'   left as it is, with an error.
#'
#'   Assistants that run R code on your computer (Claude Code, Cowork, Codex)
#'   do not need the server: the MVPapp skill is enough (see
#'   `vignette("using-ai")`).
#'
#' @returns Invisibly, a list with `rscript`, `args`, `env` (environment
#'   variables for the server), `desktop_json` (the `mcpServers` entry for
#'   Claude Desktop), `claude_code` (the command for Claude Code),
#'   `config_file` and, with `test = TRUE`, `test` (`TRUE` if the server
#'   answered). The settings are also printed.
#' @seealso [mvp_mcp_server()]
#' @examples
#' cfg <- mvp_mcp_config()
#' \dontrun{
#' mvp_mcp_config(install = TRUE, test = TRUE)   # with Claude Desktop closed
#' }
#' @export
mvp_mcp_config <- function(output_dir = NULL, install = FALSE, config_file = NULL, test = FALSE) {
  rscript <- rscript_path()
  out_dir <- full_path(output_dir %||% file.path("~", "MVP-outputs"))
  # a single-quoted R string (fits inside the double-quoted shell argument); ' and \ in the path escaped
  call    <- paste0("MVPapp::mvp_mcp_server(output_dir = '", gsub("(['\\\\])", "\\\\\\1", out_dir), "')")
  args    <- c("--no-init-file", "-e", call)
  libs    <- server_libs()
  env     <- if (length(libs)) list(R_LIBS = paste(libs, collapse = .Platform$path.sep))
  esc     <- function(x) gsub("\"", "\\\\\"", gsub("\\\\", "\\\\\\\\", x))  # JSON string: \\ and \"
  desktop_json <- paste0('{\n  "mcpServers": {\n    "mvpapp": {\n      "command": "', esc(rscript), '",\n',
                         '      "args": [', paste0('"', esc(args), '"', collapse = ", "), ']',
                         if (length(env)) paste0(',\n      "env": {"R_LIBS": "', esc(env$R_LIBS), '"}'),
                         '\n    }\n  }\n}')
  claude_code <- paste0('claude mcp add mvpapp ', if (length(env)) paste0('-e R_LIBS="', env$R_LIBS, '" '),
                        '-- "', rscript, '" --no-init-file -e "', call, '"')
  config_file <- config_file %||% claude_desktop_config_path()
  cat("Rscript on this computer:\n  ", rscript, "\n", sep = "")
  cat("Output folder:\n  ", out_dir, "\n\n", sep = "")
  cat("Claude Desktop (", config_file %||% "claude_desktop_config.json", "):\n", desktop_json, "\n\n", sep = "")
  cat("Claude Code (in a terminal):\n  ", claude_code, "\n", sep = "")
  needed  <- c("mcptools", "ellmer", if (.Platform$OS.type == "windows") "callr")
  missing <- needed[!vapply(needed, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing)) {
    cat("\nThe server needs ", paste(missing, collapse = " and "), ": install.packages(c(",
        paste0('"', missing, '"', collapse = ", "), "))\n", sep = "")
  }
  if (grepl(paste0("R-?", getRversion()), rscript, fixed = FALSE) || grepl("/Cellar/r/", rscript, fixed = TRUE)) {
    cat("\nThe Rscript path includes R's version: after upgrading R, run mvp_mcp_config() again.\n")
  }
  if (isTRUE(install)) {
    rlang::check_installed("jsonlite", reason = "to update Claude Desktop's configuration file.")
    if (is.null(config_file)) {
      stop("Give `config_file`: Claude Desktop's configuration file was not found.", call. = FALSE)
    }
    cfg <- read_desktop_config(config_file)
    if (file.exists(config_file)) {
      # an earlier backup is kept: .bak, .bak2, .bak3, ...
      backup <- paste0(config_file, ".bak")
      i <- 1
      while (file.exists(backup)) {
        i <- i + 1
        backup <- paste0(config_file, ".bak", i)
      }
      file.copy(config_file, backup)
      cat("\nBacked up the configuration to ", backup, "\n", sep = "")
    }
    cfg$mcpServers$mvpapp <- c(list(command = rscript, args = as.list(args)), if (length(env)) list(env = env))
    dir.create(dirname(config_file), recursive = TRUE, showWarnings = FALSE)
    # null = "null" keeps JSON nulls; {} for empty objects and [] for empty arrays are kept as read
    jsonlite::write_json(cfg, config_file, auto_unbox = TRUE, pretty = TRUE, null = "null")
    cat("\nAdded the mvpapp server to ", config_file, ".\n",
        "Open Claude Desktop again (if it was open, quit it completely first: from the system tray on Windows, ",
        "Claude > Quit on macOS). If the server is missing afterwards, Claude Desktop overwrote the file while it ",
        "was open: quit it, then run this again.\n", sep = "")
  }
  res <- list(rscript = rscript, args = args, env = env, desktop_json = desktop_json, claude_code = claude_code,
              config_file = config_file)
  if (isTRUE(test)) res$test <- mcp_self_test(rscript, args, env)
  invisible(res)
}

# Claude Desktop's settings as a list; an empty file counts as no settings, and a file that is not valid
# JSON is left alone, with an error that says so
read_desktop_config <- function(config_file) {
  if (!file.exists(config_file)) return(list())
  if (!any(nzchar(trimws(readLines(config_file, warn = FALSE))))) return(list())
  cfg <- tryCatch(jsonlite::read_json(config_file, simplifyVector = FALSE), error = function(e) e)
  if (inherits(cfg, "error") || !is.list(cfg)) {
    stop("Claude Desktop's settings file is not valid JSON, so nothing was changed: ", config_file, ". Correct it (or ",
         "delete it, if you do not need its settings), then run this again.",
         if (inherits(cfg, "error")) paste0("\n", conditionMessage(cfg)), call. = FALSE)
  }
  cfg
}

# Rscript of this R. Not resolved through links on macOS/Linux, so that the framework's
# "Current" version link (or Homebrew's bin/Rscript, if it is this R) survives R upgrades
rscript_path <- function() {
  exe  <- if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript"
  mine <- file.path(R.home("bin"), exe)
  if (.Platform$OS.type == "windows") return(normalizePath(mine, winslash = "/", mustWork = FALSE))
  on_path <- unname(Sys.which("Rscript"))
  if (nzchar(on_path) && startsWith(on_path, "/") &&
      identical(normalizePath(on_path, mustWork = FALSE), normalizePath(mine, mustWork = FALSE))) {
    return(on_path)
  }
  mine
}

# A full path, with "~" as the user's home folder (on Windows, not Documents)
full_path <- function(path) {
  path <- gsub("\\\\", "/", path)
  if (.Platform$OS.type == "windows" && grepl("^~(/|$)", path) && nzchar(Sys.getenv("USERPROFILE"))) {
    path <- paste0(gsub("\\\\", "/", Sys.getenv("USERPROFILE")), substring(path, 2))
  }
  normalizePath(path.expand(path), winslash = "/", mustWork = FALSE)
}

# Package libraries other than R's own, so that the server finds the packages wherever they are
server_libs <- function() {
  norm <- function(x) normalizePath(x, winslash = "/", mustWork = FALSE)
  libs <- norm(.libPaths())
  unique(libs[!libs %in% norm(c(.Library, .Library.site))])
}

# Start the server as Claude would and send it MCP's first message. Only JSON may reach
# standard output: anything else there (e.g. from .Rprofile) breaks the connection.
# With processx, the server's input stays open until it answers (as with Claude); without
# it, the messages come from a file, and the server may stop at its end before answering.
mcp_self_test <- function(rscript, args, env = NULL, timeout = 120, compile = TRUE) {
  cat("\nTesting: starting the server as Claude would...\n")
  msgs <- c(paste0('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18",',
                   '"capabilities":{},"clientInfo":{"name":"mvp_mcp_config","version":"', mvp_version(), '"}}}'),
            '{"jsonrpc":"2.0","method":"notifications/initialized"}',
            '{"jsonrpc":"2.0","id":2,"method":"tools/list"}')
  err_file <- tempfile()
  on.exit(unlink(err_file), add = TRUE)
  answered <- function(x) any(grepl('"id":1,"result"', x, fixed = TRUE) & grepl("serverInfo", x, fixed = TRUE))
  compiled <- NA   # not tested (without processx, or when the server did not start)
  start <- Sys.time()
  if (requireNamespace("processx", quietly = TRUE)) {
    # a temporary folder of its own: Rscript leaves files there when the server is stopped (Windows)
    child_tmp <- tempfile("mcp-test-")
    dir.create(child_tmp)
    p <- tryCatch(processx::process$new(rscript, args, stdin = "|", stdout = "|", stderr = err_file,
                                        env = c("current", unlist(env), TMPDIR = child_tmp, TMP = child_tmp,
                                                TEMP = child_tmp)),
                  error = function(e) { writeLines(conditionMessage(e), err_file); NULL })
    if (!is.null(p)) on.exit(p$kill(), add = TRUE)
    on.exit(unlink(child_tmp, recursive = TRUE), add = TRUE)   # after the server has stopped
    out <- character()
    if (!is.null(p)) {
      p$write_input(paste0(msgs[1], "\n"))
      while (!answered(out) && p$is_alive() && difftime(Sys.time(), start, units = "secs") < timeout) {
        p$poll_io(1000)
        out <- c(out, p$read_output_lines())
      }
      if (answered(out)) {   # then the tool list
        p$write_input(paste0(msgs[2:3], "\n", collapse = ""))
        t2 <- Sys.time()
        while (!any(grepl('"id":2,', out, fixed = TRUE)) && p$is_alive() &&
               difftime(Sys.time(), t2, units = "secs") < 30) {
          p$poll_io(1000)
          out <- c(out, p$read_output_lines())
        }
        # and a model: compiling starts the compiler, which hung inside the server on Windows (#95)
        if (compile && any(grepl('"id":2,', out, fixed = TRUE))) {
          p$write_input(paste0('{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mvp_load_model",',
                               '"arguments":{"template":"1cmt"}}}\n'))
          t3 <- Sys.time()
          while (!any(grepl('"id":3,', out, fixed = TRUE)) && p$is_alive() &&
                 difftime(Sys.time(), t3, units = "secs") < 120) {
            p$poll_io(1000)
            out <- c(out, p$read_output_lines())
          }
          compiled <- any(grepl('"id":3,', out, fixed = TRUE) & grepl("compiled from template", out, fixed = TRUE))
          compile_secs <- round(as.numeric(difftime(Sys.time(), t3, units = "secs")), 1)
          compile_answer <- grep('"id":3,', out, value = TRUE, fixed = TRUE)
        }
      } else if (!p$is_alive()) {
        out <- c(out, p$read_all_output_lines())
      }
    }
    status <- if (is.null(p)) 127L else p$get_exit_status() %||% "still running"
  } else {
    input <- tempfile(fileext = ".jsonl"); out_file <- tempfile()
    on.exit(unlink(c(input, out_file)), add = TRUE)
    writeLines(msgs, input)
    if (length(env$R_LIBS)) {
      old <- Sys.getenv("R_LIBS", unset = NA)
      Sys.setenv(R_LIBS = env$R_LIBS)
      on.exit(if (is.na(old)) Sys.unsetenv("R_LIBS") else Sys.setenv(R_LIBS = old), add = TRUE)
    }
    quote_arg <- function(x) if (.Platform$OS.type == "windows") paste0('"', gsub('"', '\\\\"', x), '"') else shQuote(x)
    status <- suppressWarnings(tryCatch(
      system2(rscript, vapply(args, quote_arg, character(1), USE.NAMES = FALSE), stdin = input, stdout = out_file,
              stderr = err_file, timeout = timeout),
      error = function(e) { writeLines(conditionMessage(e), err_file); 127L }))
    out <- if (file.exists(out_file)) readLines(out_file, warn = FALSE) else character()
  }
  secs  <- round(as.numeric(difftime(Sys.time(), start, units = "secs")), 1)
  err   <- if (file.exists(err_file)) readLines(err_file, warn = FALSE) else character()
  ok    <- answered(out)
  noise <- out[!grepl("^\\s*\\{", out) & nzchar(trimws(out))]
  n_tools <- lengths(regmatches(out, gregexpr('"inputSchema"', out, fixed = TRUE)))
  if (ok && !length(noise) && isFALSE(compiled)) {
    cat("PROBLEM: the server started, with ", sum(n_tools), " tools, but could not compile a model",
        if (length(compile_answer)) ":\n" else paste0(" (no answer after ", compile_secs, " s).\n"), sep = "")
    if (length(compile_answer)) {
      txt <- tryCatch(jsonlite::fromJSON(compile_answer[1])$result$content$text, error = function(e) compile_answer[1])
      cat(paste0("  ", utils::head(strsplit(paste(txt, collapse = "\n"), "\n")[[1]], 12), "\n"), sep = "")
    }
    cat("Check that the C++ compiler works (Rtools on Windows): pkgbuild::check_build_tools(debug = TRUE).\n")
  } else if (ok && !length(noise)) {
    cat("OK: the server started and answered in ", secs, " s",
        if (sum(n_tools)) paste0(", with ", sum(n_tools), " tools"),
        if (isTRUE(compiled)) paste0(", and compiled a model in ", compile_secs, " s"), ".\n", sep = "")
  } else if (ok) {
    cat("PROBLEM: the server answered, but R also printed this to standard output, which breaks the connection:\n",
        paste0("  ", utils::head(noise, 10), "\n"), sep = "")
  } else {
    cat("FAILED: the server did not answer (exit status ", status, ", after ", secs, " s). R printed:\n",
        paste0("  ", utils::tail(c(out, err), 30), "\n"), sep = "")
    if (!requireNamespace("processx", quietly = TRUE)) {
      cat("If R printed no error, install the processx package and test again (a more reliable test).\n")
    }
  }
  invisible(ok && !length(noise) && !isFALSE(compiled))
}

# Claude Desktop's settings file. On Windows newer installations keep it under
# %LOCALAPPDATA%/Claude-Data/<account folder>/, Microsoft Store installations under
# %LOCALAPPDATA%/Packages/<Claude package>/LocalCache/Roaming/Claude/, older ones under %APPDATA%/Claude/.
# The first of these places that has the file wins (the most recently changed one within a place). If neither
# of the newer places has it, but one has the folder (a new installation), the file belongs in that folder.
claude_desktop_config_path <- function(sys = Sys.info()[["sysname"]]) {
  file <- "claude_desktop_config.json"
  if (identical(sys, "Windows")) {
    slash <- function(x) gsub("\\\\", "/", x)
    local <- slash(Sys.getenv("LOCALAPPDATA"))
    roaming <- slash(Sys.getenv("APPDATA"))
    newest <- function(paths) {
      paths <- paths[file.exists(paths)]
      if (length(paths)) paths[which.max(file.mtime(paths))] else character()
    }
    if (nzchar(local)) {
      folders <- c(file.path(local, "Claude-Data", "*"),
                   file.path(local, "Packages", "*Claude*", "LocalCache", "Roaming", "Claude"))
      for (folder in folders) {
        found <- newest(Sys.glob(file.path(folder, file)))
        if (length(found)) return(found)
      }
      for (folder in folders) {
        found <- newest(Filter(dir.exists, Sys.glob(folder)))
        if (length(found)) return(file.path(found, file))
      }
    }
    if (nzchar(roaming)) return(file.path(roaming, "Claude", file))
  } else if (identical(sys, "Darwin")) {
    return(path.expand(file.path("~/Library/Application Support/Claude", file)))
  }
  NULL
}
