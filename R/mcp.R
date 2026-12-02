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

mcp_lines <- function(...) paste(c(...), collapse = "\n")

# A file name inside the output folder (no directories from the caller)
mcp_output_path <- function(output_dir, file_name, default, ext) {
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  name <- if (is.null(file_name) || !nzchar(file_name)) default else basename(file_name)
  name <- gsub("[^A-Za-z0-9._-]", "_", name)
  if (!grepl(paste0("\\.", ext, "$"), name, ignore.case = TRUE)) name <- paste0(name, ".", ext)
  file.path(normalizePath(output_dir, mustWork = TRUE), name)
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
  if (!all(ok)) stop("`", what, "` must look like \"CL = 3, VC = 10\"; could not read: ", paste(x[!ok], collapse = ", "), call. = FALSE)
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
  if (length(bad)) stop("In `doses`, ", paste(bad, collapse = ", "), " must have one value per regimen (", k, ").", call. = FALSE)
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

mcp_times <- function(end, every, times) {
  if (!is.null(times) && length(times) > 0) return(mvp_times(times = as.numeric(mcp_vector(times))))
  mvp_times(end = end %||% 24, every = every %||% 1)
}

mcp_population <- function(population) {
  if (is.null(population) || length(population) == 0) return(NULL)
  p <- as.list(population)
  rng <- function(lo, hi, default) {
    if (is.null(p[[lo]]) && is.null(p[[hi]])) return(default)
    c(p[[lo]] %||% default[1], p[[hi]] %||% default[2])
  }
  db <- p$db %||% "None"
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
  data <- if (!is.null(p$data_file) && nzchar(p$data_file)) read_csv_file(p$data_file)
  mvp_population(n = p$n %||% 20, db = db,
                 age = if (is.null(p$age_min) && is.null(p$age_max)) NULL else c(p$age_min %||% 0, p$age_max %||% 120),
                 wt = rng("wt_min", "wt_max", c(0, 200)), bmi = rng("bmi_min", "bmi_max", c(0, 70)),
                 prop_male = p$prop_male %||% 0.5, seed = p$seed %||% 1234, covariates = covs,
                 data = data, data_columns = if (!is.null(data)) unlist(p$data_columns))
}

read_csv_file <- function(path) {
  path <- path.expand(path)
  if (!file.exists(path)) stop("File not found: ", path, call. = FALSE)
  as.data.frame(data.table::fread(path))
}

# What was simulated, so that the assistant can report its assumptions
mcp_settings_text <- function(sim) {
  ev  <- as.data.frame(sim$events)
  ev  <- ev[, intersect(c("time", "amt", "cmt", "ii", "addl", "tinf", "rate"), names(ev)), drop = FALSE]
  # a single dose has no interval
  if ("addl" %in% names(ev)) ev$ii[ev$addl == 0] <- 0 else ev$ii <- NULL
  p   <- unlist(as.list(mrgsolve::param(sim$model)))
  t   <- sim$times
  out <- c("Dosing used (time, amount, compartment; addl = additional doses after the first):", mcp_table(ev),
           paste0("Parameters used: ", paste(names(p), signif(p, 4), sep = " = ", collapse = ", "),
                  if (identical(sim$type, "sensitivity")) paste0(" (", sim$settings$param, " varied as listed)")),
           paste0("Sampling: ", length(t), " times from ", min(t), " to ", max(t), " (model time units)"))
  if (!is.null(sim$population) && ncol(sim$population) > 1) {
    pop <- sim$population
    covs <- setdiff(names(pop)[vapply(pop, is.numeric, logical(1))], c("ID", "AGEMO", "HT", "BSA", "SEX"))
    out <- c(out, paste0("Population: ", nrow(pop), " subjects; ",
                         paste(vapply(covs, function(v) paste0(v, " ", paste(signif(range(pop[[v]]), 3), collapse = "-")),
                                      character(1)), collapse = ", ")))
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
#'   fixing prompt. For NONMEM models, the loaded model is compared with the
#'   final estimates in the `.ext` file. Translated code is saved in
#'   `output_dir`.
#'
#'   The tools: `mvp_guide`, `mvp_list_templates`, `mvp_load_model`,
#'   `mvp_simulate`, `mvp_sensitivity`, `mvp_batch`, `mvp_exposures`,
#'   `mvp_target`, `mvp_compare`, `mvp_plot`, `mvp_save_data`, `mvp_bundle`,
#'   `mvp_open_in_app`, `mvp_nca` and `mvp_plot_dataset`. Each calls the
#'   scripting function of the same name (see [mvp_simulate()]);
#'   `mvp_guide` returns the assistant guide (`SKILL.md`).
#'
#' @section Configuration:
#' Claude Desktop (`claude_desktop_config.json`):
#' ```json
#' {
#'   "mcpServers": {
#'     "mvpapp": {
#'       "command": "Rscript",
#'       "args": ["-e", "MVPapp::mvp_mcp_server(output_dir = '~/MVP-outputs')"]
#'     }
#'   }
#' }
#' ```
#' On Windows, R is usually not on the `PATH`: use the full path of
#' `Rscript.exe`. [mvp_mcp_config()] writes these settings for you.
#'
#' Claude Code (in a terminal):
#' ```bash
#' claude mcp add mvpapp -- Rscript -e "MVPapp::mvp_mcp_server(output_dir = '~/MVP-outputs')"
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
  output_dir <- path.expand(output_dir)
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
                         if (length(state$models)) paste0(" (loaded: ", paste(names(state$models), collapse = ", "), ")"),
                         ".", call. = FALSE)
    m
  }
  get_result <- function(result_id) {
    r <- state$results[[result_id %||% ""]]
    if (is.null(r)) stop("No result '", result_id, "'",
                         if (length(state$results)) paste0(" (available: ", paste(names(state$results), collapse = ", "), ")"),
                         ".", call. = FALSE)
    r
  }
  keep_result <- function(x) {
    id <- new_id("s")
    state$results[[id]] <- x
    id
  }
  read_data <- read_csv_file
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
    paste("Dosing regimens as parallel arrays, one entry per regimen. A 100 mg loading dose then 50 mg",
          "weekly x 12 from week 1: {amt: [100, 50], ii: [0, 168], n: [1, 12], start: [0, 168]}"),
    amt   = ellmer::type_array(n(), "Dose amounts (model amount units, e.g. mg)"),
    ii    = num_array("Dosing intervals (model time units, e.g. hours); needed when n > 1"),
    n     = num_array("Total number of doses of each regimen (default 1)"),
    start = num_array("Time of the first dose of each regimen (default 0)"),
    cmt   = ellmer::type_array(t(), "Dosing compartment names (default: the model's first compartment)", required = FALSE),
    tinf  = num_array("Infusion durations (0 = bolus/oral)"),
    .required = FALSE)
  sim_args <- list(
    model_id = t("Id of a model from mvp_load_model, e.g. 'm1'"),
    doses    = dose_items,
    end      = opt_n("Last sampling time (model time units, usually hours; default 24)"),
    every    = opt_n("Time between samples (default 1)"),
    times    = ellmer::type_array(n(), "Explicit sampling times (instead of end/every)", required = FALSE),
    params   = name_value("Parameter values to change for this run, e.g. 'CL = 3, VC = 10'"),
    time_unit = ellmer::type_enum(c("hours", "days", "weeks", "months"), "Unit of the x axis of plots (default hours)", required = FALSE)
  )

  tools <- list()

  tools$templates <- ellmer::tool(
    function() mcp_table(mvp_templates()),
    name = "mvp_list_templates",
    description = "List MVPapp's built-in model templates (id, name, description). Use an id with mvp_load_model. (New to MVPapp? Read mvp_guide first.)"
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

  tools$load_model <- ellmer::tool(
    function(template = NULL, code = NULL, model_file = NULL, ext_file = NULL, params = NULL, translated_from = NULL) {
      blank <- function(x) if (is.null(x) || !nzchar(x)) NULL else x
      template <- blank(template); code <- blank(code); model_file <- blank(model_file)
      ext_file <- blank(ext_file); translated_from <- blank(translated_from)
      via <- NULL
      if (!is.null(model_file)) {
        model_file <- path.expand(model_file)
        m <- read_model_file(model_file)
        if (m$kind == "mrgsolve") {
          code <- m$code
        } else if (m$kind == "nonmem") {
          ext <- find_ext_file(model_file, ext_file)
          if (!is.null(ext) && has_nonmem2mrgsolve()) {
            code <- mvp_translate_nonmem(model_file, ext)
            via <- paste0("nonmem2mrgsolve (final estimates from ", basename(ext), ")")
            translated_from <- model_file
            ext_file <- ext
          } else {
            return(translation_request(model_file, ext, paste0(
              basename(model_file), " is a NONMEM model; MVPapp needs it in mrgsolve. ",
              if (is.null(ext)) "There is no .ext file next to it, so the automatic translation (nonmem2mrgsolve) cannot be used."
              else "The automatic translation needs the 'nonmem2mrgsolve' package, which is not installed.")))
          }
        } else {
          return(translation_request(model_file, NULL, paste0(basename(model_file), " describes a model in words or ",
                                                               "equations (not mrgsolve code); MVPapp needs it in mrgsolve.")))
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
          paste0("Fix the code following the instructions below, then call mvp_load_model again with the corrected ",
                 "`code`", if (!is.null(translated_from)) paste0(" and `translated_from` = '", translated_from, "'"), "."),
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
      if (length(warns)) out <- c(out, paste0("mrgsolve warnings (check these): ", paste(unique(warns), collapse = "; ")))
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
        out <- c(out, paste0("NONMEM final estimates (", basename(ext), ") and the matching mrgsolve values:"), mcp_table(cmp),
                 if (any(cmp$mrgsolve == "NOT FOUND"))
                   paste("Rows marked NOT FOUND have no mrgsolve value equal to the estimate. Check them (e.g. a value",
                         "on another scale, an SD instead of a variance, or a fixed value) and tell the user."))
      }
      mcp_lines(c(out, "Parameter names are case-sensitive. Report any parameter you set or assumed (e.g. peripheral volume) to the user."))
    },
    name = "mvp_load_model",
    description = paste("Load a model: a built-in template (see mvp_list_templates), mrgsolve code, or a model file",
                        "(.cpp / mrgsolve code, code saved from the MVPapp editor, a NONMEM control stream .ctl/.mod,",
                        "or a PDF/text describing a model). NONMEM models are translated automatically when possible;",
                        "otherwise the result holds MVPapp's translation instructions for you to follow. If code does not",
                        "compile, the result holds the compiler errors and fixing instructions. On success it returns the",
                        "model id and its parameters, compartments, outputs, OMEGA and SIGMA (and, for NONMEM models, a",
                        "comparison with the final estimates). Map the user's names to the model's (e.g. 'Vc' -> 'VC')."),
    arguments = list(template = opt_t("Template id, e.g. '2cmt'"),
                     code = opt_t("mrgsolve model code"),
                     model_file = opt_t("Path to a model file on the user's computer"),
                     ext_file = opt_t("NONMEM .ext file (final estimates), if not next to the control stream"),
                     params = name_value("Parameter values to set, e.g. 'VC = 10, CL = 3'"),
                     translated_from = opt_t("When `code` is your translation of a file: that file's path"))
  )

  tools$simulate <- ellmer::tool(
    function(model_id, doses = NULL, end = NULL, every = NULL, times = NULL, params = NULL, time_unit = "hours",
             population = NULL, omega = NULL, wt_based_dosing = FALSE, seed = 1000, var = NULL) {
      om <- mcp_named_values(omega, "omega")
      sim <- mvp_simulate(get_model(model_id), dose = mcp_doses(doses), times = mcp_times(end, every, times),
                          params = mcp_named_values(params, "params"), population = mcp_population(population),
                          omega = if (is.null(om)) NULL else unlist(om), wt_based_dosing = isTRUE(wt_based_dosing),
                          seed = seed, time_unit = time_unit %||% "hours")
      id <- keep_result(sim)
      ex <- mvp_exposures(sim, var, summarise = identical(sim$type, "population"))
      mcp_lines(paste0("Result ", id, ": ", utils::capture.output(print(sim))[1]),
                paste0(length(unique(sim$data$ID)), " subjects/runs, ", nrow(sim$data), " rows."),
                mcp_settings_text(sim),
                paste0("Exposure metrics of ", ex$.varname[1], " over the whole simulation",
                       if (identical(sim$type, "population")) " (across subjects)" else "", ":"),
                mcp_table(ex[setdiff(names(ex), c(".varname", "USUBJID"))]),
                "Next: mvp_plot, mvp_exposures (time windows), mvp_bundle (reproducible R code), mvp_save_data.")
    },
    name = "mvp_simulate",
    description = paste("Simulate a model: a typical subject without variability, or, with `population`, a population",
                        "with between-subject and residual variability (covariates such as WT from the database replace",
                        "the model parameter of the same name). Returns a result id, the settings used and exposure",
                        "metrics. Tell the user every assumption you made for details they did not give",
                        "(dosing compartment/route, start of maintenance doses, parameters left at template values)."),
    arguments = c(sim_args, list(
      population = ellmer::type_object(
        "Population with variability. Omit for a typical subject.",
        n = n("Number of subjects"),
        db = ellmer::type_enum(c("None", "NHANES", "CDC", "WHO"), "Virtual patient database (default None: no covariates)", required = FALSE),
        age_min = opt_n("Minimum age in years"), age_max = opt_n("Maximum age in years (inclusive, compared in months)"),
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
        .required = FALSE),
      omega = name_value("OMEGA variances (diagonal) to change, e.g. 'ECL = 0.1'"),
      wt_based_dosing = opt_b("Doses are per kg (multiplied by WT)"),
      seed = opt_n("Seed for the variability (default 1000)"),
      var = opt_t("Output for the exposure summary (default: the model's first output)")))
  )

  tools$sensitivity <- ellmer::tool(
    function(model_id, param, values, doses = NULL, end = NULL, every = NULL, times = NULL, params = NULL,
             time_unit = "hours", var = NULL) {
      s <- mvp_sensitivity(get_model(model_id), param = param, values = as.numeric(mcp_vector(values)), dose = mcp_doses(doses),
                           times = mcp_times(end, every, times), params = mcp_named_values(params, "params"),
                           time_unit = time_unit %||% "hours")
      id <- keep_result(s)
      ex <- mvp_exposures(s, var)
      mcp_lines(paste0("Result ", id, ": ", param, " = ", paste(signif(s$settings$values, 4), collapse = ", ")),
                mcp_settings_text(s),
                paste0("Exposure metrics of ", ex$.varname[1], " per value:"),
                mcp_table(ex[setdiff(names(ex), c(".varname", "USUBJID", "ID", ".param"))]))
    },
    name = "mvp_sensitivity",
    description = "Single-parameter sensitivity analysis: simulate a typical subject once for each value of one parameter (usually min, mid, max).",
    arguments = c(sim_args, list(param = t("Parameter to vary"),
                                 values = ellmer::type_array(n(), "Values of the parameter"),
                                 var = opt_t("Output for the exposure table")))
  )

  tools$batch <- ellmer::tool(
    function(model_id, doses = NULL, end = NULL, every = NULL, times = NULL, params = NULL, time_unit = "hours",
             include = NULL, exclude = NULL, lower = 0.5, upper = 1.5, gradient = FALSE, var = NULL, metric = "AUC") {
      bt <- mvp_batch(get_model(model_id), dose = mcp_doses(doses), times = mcp_times(end, every, times),
                      params = mcp_named_values(params, "params"), include = mcp_vector(include), exclude = mcp_vector(exclude),
                      lower = lower, upper = upper, gradient = isTRUE(gradient), time_unit = time_unit %||% "hours")
      id <- keep_result(bt)
      ex <- mvp_exposures(bt, var)
      ref <- ex[ex$.cat == "Reference", metric][1]
      tab <- ex[ex$.cat %in% c("Lower", "Upper"), c(".paramname", ".cat", metric)]
      tab$pct_change <- round(100 * (tab[[metric]] - ref) / ref, 1)
      mcp_lines(paste0("Result ", id, ": batch runs (each parameter x ", lower, " and x ", upper, ")."),
                paste0("Reference ", metric, " of ", ex$.varname[1], ": ", signif(ref, 4)),
                mcp_table(tab[order(-abs(tab$pct_change)), ]),
                "Plot with mvp_plot (type 'tornado' or 'spider').")
    },
    name = "mvp_batch",
    description = "Batch sensitivity analysis (tornado/spider): set each parameter in turn to a lower and an upper multiple of its value.",
    arguments = c(sim_args, list(
      include = ellmer::type_array(t(), "Parameters to vary (default all)", required = FALSE),
      exclude = ellmer::type_array(t(), "Parameters to leave out (e.g. covariate exponents)", required = FALSE),
      lower = opt_n("Lower multiplier (default 0.5)"), upper = opt_n("Upper multiplier (default 1.5)"),
      gradient = opt_b("Also run 3 values between each bound and the reference"),
      var = opt_t("Output to summarise"),
      metric = ellmer::type_enum(c("AUC", "Cmax", "Cmin", "Cavg", "Clast"), "Metric for the summary (default AUC)", required = FALSE)))
  )

  tools$exposures <- ellmer::tool(
    function(result_id, var = NULL, start = NULL, end = NULL, summarise = TRUE) {
      x  <- get_result(result_id)
      ex <- mvp_exposures(x, var, start = start, end = end, summarise = isTRUE(summarise))
      mcp_lines(paste0("Exposure metrics of ", ex$.varname[1], " in [", start %||% "start", ", ", end %||% "end",
                       "] (times in model time units):"),
                mcp_table(ex[setdiff(names(ex), ".varname")]))
    },
    name = "mvp_exposures",
    description = "Exposure metrics (Cmin, Cmax, Cavg, Clast, AUC, Tmax, Tmin) of a result in a time window, e.g. the last dosing interval.",
    arguments = list(result_id = t("Result id, e.g. 's1'"), var = opt_t("Output (default: first output)"),
                     start = opt_n("Window start (model time units)"), end = opt_n("Window end"),
                     summarise = opt_b("Population results: summary across subjects (default true) instead of one row per subject"))
  )

  tools$plot <- ellmer::tool(
    function(result_id, var = NULL, log_y = FALSE, title = NULL, type = "tornado", metric = "AUC", display = "Percentage",
             window_start = NULL, window_end = NULL, interval_lower = 0.025, interval_upper = 0.975,
             individuals = FALSE, target = NULL, data_file = NULL, data_y = "DV", file_name = NULL, width = 8, height = 5) {
      x <- get_result(result_id)
      window <- if (!is.null(window_start) || !is.null(window_end)) c(window_start %||% 0, window_end %||% max(x$data$TIME))
      p <- mvp_plot(x, var, log_y = isTRUE(log_y), title = title, type = type, metric = metric, display = display,
                    window = window, interval = c(interval_lower, interval_upper), individuals = isTRUE(individuals),
                    target = target, observed = if (!is.null(data_file)) read_data(data_file), observed_y = data_y %||% "DV")
      save_plot(p, file_name, paste0(result_id, "_plot"), width, height)
    },
    name = "mvp_plot",
    description = paste("Plot a result as in the app and save it as a PNG: typical-subject profile, population median and",
                        "prediction interval (or individual profiles), sensitivity profiles, or tornado/spider for batch results.",
                        "Returns the image and the file path."),
    arguments = list(result_id = t("Result id"), var = opt_t("Output to plot (default: first output)"),
                     log_y = opt_b("Log y axis"), title = opt_t("Plot title"),
                     type = ellmer::type_enum(c("tornado", "spider"), "Batch results only", required = FALSE),
                     metric = ellmer::type_enum(c("AUC", "Cmax", "Cmin", "Cavg", "Clast", "Tmax", "Tmin"), "Batch results only", required = FALSE),
                     display = ellmer::type_enum(c("Percentage", "Ratio", "Value"), "Batch results only", required = FALSE),
                     window_start = opt_n("Time window start (model time units): the x range shown (typical/population), the shaded area (sensitivity) or the metric window (batch)"),
                     window_end = opt_n("Time window end"),
                     interval_lower = opt_n("Population: lower quantile (default 0.025)"),
                     interval_upper = opt_n("Population: upper quantile (default 0.975)"),
                     individuals = opt_b("Population: individual profiles instead of the interval"),
                     target = opt_n("Draw a target value as a dashed line (see mvp_target for % above it)"),
                     data_file = opt_t("CSV of observed data to overlay (columns ID, TIME and data_y; TIME in model time units)"),
                     data_y = opt_t("Observed column to overlay (default DV)"),
                     file_name = opt_t("File name (saved in the output folder)"),
                     width = opt_n("Width in inches (default 8)"), height = opt_n("Height in inches (default 5)"))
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
    function(result_id, file_name = NULL) {
      path <- mcp_output_path(output_dir, file_name, paste0(result_id, "_bundle"), "zip")
      mvp_bundle(get_result(result_id), path)
      paste0("Reproducible bundle saved to ", path, ". It holds model.cpp, simulation.R (a standalone mrgsolve script ",
             "with all settings), the covariates (population runs) and a README. Population results match the ",
             "bundle to 5 significant digits (MVPapp rounds population output on purpose).")
    },
    name = "mvp_bundle",
    description = "Write the reproducible bundle (.zip with standalone R code) of an mvp_simulate result.",
    arguments = list(result_id = t("Result id of an mvp_simulate result"), file_name = opt_t("File name"))
  )

  tools$nca <- ellmer::tool(
    function(data_file, subject = "ID", time = "TIME", conc = "DV", dose = "AMT", keys = NULL,
             route = "Extravascular", dur = 0, down = "Linear", report = FALSE) {
      d <- read_data(data_file)
      report_path <- if (isTRUE(report)) mcp_output_path(output_dir, NULL, "nca_report", "pdf")
      res <- mvp_nca(d, subject = subject, time = time, conc = conc, dose = dose, keys = keys, route = route,
                     dur = dur, down = down, report = report_path)
      csv <- mcp_output_path(output_dir, NULL, "nca_results", "csv")
      data.table::fwrite(res, csv)
      key_cols <- intersect(c(subject, keys, "CMAX", "TMAX", "AUCLST", "AUCIFO", "LAMZHL", "CLFO", "CLO", "VZFO", "VZO"), names(res))
      mcp_lines(paste0("NCA of ", nrow(res), " profiles. All parameters saved to ", csv,
                       if (!is.null(report_path)) paste0("; PDF report: ", report_path), "."),
                mcp_table(res[key_cols]))
    },
    name = "mvp_nca",
    description = "Non-compartmental analysis of a dataset (CSV file, one row per record) with the app's NCA (NonCompart).",
    arguments = list(data_file = t("Path of a CSV file"), subject = opt_t("Subject column (default ID)"),
                     time = opt_t("Time column (default TIME)"), conc = opt_t("Concentration column (default DV)"),
                     dose = opt_t("Dose column (default AMT)"),
                     keys = opt_t("Extra grouping column, e.g. a period or dose group"),
                     route = ellmer::type_enum(c("Extravascular", "Bolus", "Infusion"), "Route (default Extravascular)", required = FALSE),
                     dur = opt_n("Infusion duration"),
                     down = ellmer::type_enum(c("Linear", "Log"), "AUC method (default Linear)", required = FALSE),
                     report = opt_b("Also write the PDF report"))
  )

  tools$plot_dataset <- ellmer::tool(
    function(data_file, x, y, kind = "general", color = NULL, facet = NULL, median_line = FALSE, boxplot = FALSE,
             log_y = FALSE, page = 1, nrow = 4, ncol = 4, dose = NULL, all_pages = FALSE, file_name = NULL) {
      d <- read_data(data_file)
      if (identical(kind, "individual")) {
        if (isTRUE(all_pages)) {
          path <- mcp_output_path(output_dir, file_name, "individual_plots", "pdf")
          mvp_ind_plot(d, x, y, nrow = nrow, ncol = ncol, color = color, dose = dose, log_y = isTRUE(log_y), file = path)
          return(paste0("All pages saved to ", path))
        }
        p <- mvp_ind_plot(d, x, y, page = page, nrow = nrow, ncol = ncol, color = color, dose = dose, log_y = isTRUE(log_y))
      } else {
        p <- mvp_data_plot(d, x, y, color = color, facet = facet, median_line = isTRUE(median_line),
                           boxplot = isTRUE(boxplot), log_y = isTRUE(log_y))
      }
      path <- mcp_output_path(output_dir, file_name, paste0(kind, "_plot"), "png")
      ggplot2::ggsave(path, p, width = 9, height = 6, dpi = 150)
      list(ellmer::ContentText(paste0("Plot saved to ", path)), ellmer::content_image_file(path, resize = "none"))
    },
    name = "mvp_plot_dataset",
    description = "Plot a dataset (CSV file) as on the app's Data Exploration page: a general plot of y vs x, or individual plots per subject.",
    arguments = list(data_file = t("Path of a CSV file with an ID column"), x = t("X column"), y = t("Y column"),
                     kind = ellmer::type_enum(c("general", "individual"), "Plot kind (default general)", required = FALSE),
                     color = opt_t("Column to colour by"), facet = opt_t("General plot: column to facet by"),
                     median_line = opt_b("General plot: add a median line"), boxplot = opt_b("General plot: box plots"),
                     log_y = opt_b("Log y axis"), page = opt_n("Individual plots: page"),
                     nrow = opt_n("Individual plots: rows per page"), ncol = opt_n("Individual plots: columns per page"),
                     dose = opt_t("Individual plots: dose column for dose bars (needs EVID)"),
                     all_pages = opt_b("Individual plots: write all pages to a PDF"),
                     file_name = opt_t("File name"))
  )

  tools$compare <- ellmer::tool(
    function(result_ids, names = NULL, type = "profile", var = NULL, metric = "AUC", start = NULL, end = NULL,
             target = NULL, log_y = FALSE, window_start = NULL, window_end = NULL, data_file = NULL, data_y = "DV",
             title = NULL, file_name = NULL) {
      sims <- get_results(result_ids, names)
      if (identical(type, "table")) {
        tab <- mvp_compare(sims, var = mcp_vector(var), type = "table", start = start, end = end)
        return(mcp_lines(paste0("Exposure metrics in [", start %||% "start", ", ", end %||% "end", "]:"), mcp_table(tab, 60)))
      }
      window <- if (!is.null(window_start) || !is.null(window_end)) c(window_start %||% 0, window_end %||% max(sims[[1]]$data$TIME))
      p <- mvp_compare(sims, var = mcp_vector(var), type = type, metric = metric, start = start, end = end, target = target,
                       log_y = isTRUE(log_y), window = window, title = title,
                       observed = if (!is.null(data_file)) read_data(data_file), observed_y = data_y %||% "DV")
      save_plot(p, file_name, paste0("compare_", type, "_", paste(mcp_vector(result_ids), collapse = "_")))
    },
    name = "mvp_compare",
    description = paste("Compare two or more mvp_simulate results (doses, regimens, populations or models), as the app's",
                        "Model 1 vs Model 2: profiles in one plot, box plots of an exposure metric, or a table of metrics."),
    arguments = list(result_ids = ellmer::type_array(t(), "Result ids to compare, e.g. ['s1', 's2']"),
                     names = ellmer::type_array(t(), "Names in the legend, one per result, e.g. ['50 mg', '100 mg']", required = FALSE),
                     type = ellmer::type_enum(c("profile", "exposure", "table"), "profile plot (default), exposure box plots, or a table", required = FALSE),
                     var = opt_t("Output (default: each model's first output)"),
                     metric = ellmer::type_enum(c("AUC", "Cmax", "Cmin", "Cavg", "Clast", "Tmax", "Tmin"), "Exposure box plots: metric", required = FALSE),
                     start = opt_n("Exposure metric window start (model time units)"), end = opt_n("Window end"),
                     target = opt_n("Profile plot: target value as a dashed line"), log_y = opt_b("Log y axis"),
                     window_start = opt_n("Profile plot: x range shown, start"), window_end = opt_n("x range end"),
                     data_file = opt_t("CSV of observed data to overlay"), data_y = opt_t("Observed column (default DV)"),
                     title = opt_t("Plot title"), file_name = opt_t("File name"))
  )

  tools$target <- ellmer::tool(
    function(result_ids, target, var = NULL, at = NULL, metric = NULL, start = NULL, end = NULL, below = FALSE) {
      sims <- get_results(result_ids)
      tab <- mvp_target(sims, target = target, var = var, at = if (length(at)) as.numeric(mcp_vector(at)),
                        metric = metric, start = start, end = end, above = !isTRUE(below))
      mcp_lines(paste0("Subjects ", if (isTRUE(below)) "below" else "above", " the target of ", target, ":"), mcp_table(tab, 60))
    },
    name = "mvp_target",
    description = paste("Target attainment, as the app's Threshold Calculations: the % of subjects above (or below) a target",
                        "value at given times (e.g. troughs), or for an exposure metric in a time window (e.g. Cmin in the",
                        "last dosing interval). Give `at` or `metric`."),
    arguments = list(result_ids = ellmer::type_array(t(), "Result ids, e.g. ['s1'] or ['s1', 's2'] to compare"),
                     target = n("Target value, in the output's units"), var = opt_t("Output (default: first output)"),
                     at = ellmer::type_array(n(), "Times (model time units, must be sampling times)", required = FALSE),
                     metric = ellmer::type_enum(c("Cmin", "Cmax", "Cavg", "AUC", "Clast"), "Instead of `at`: exposure metric", required = FALSE),
                     start = opt_n("Metric window start"), end = opt_n("Metric window end"),
                     below = opt_b("Count subjects below the target instead of above"))
  )

  tools$open_in_app <- ellmer::tool(
    function(result_id, result_id_2 = NULL, data_file = NULL, data_y = "DV") {
      x  <- get_result(result_id)
      x2 <- if (!is.null(result_id_2) && nzchar(result_id_2)) get_result(result_id_2)
      notes <- character(0)
      url <- withCallingHandlers(
        mvp_open_in_app(x, x2 = x2, observed = if (!is.null(data_file)) read_data(data_file), observed_y = data_y %||% "DV",
                        background = TRUE),
        message = function(m) { notes <<- c(notes, trimws(conditionMessage(m))); invokeRestart("muffleMessage") },
        warning = function(w) { notes <<- c(notes, conditionMessage(w)); invokeRestart("muffleWarning") })
      mcp_lines(paste0("MVPapp is opening in the user's browser at ", url, " with ", result_id,
                       if (!is.null(x2)) paste0(" as Model 1 and ", result_id_2, " as Model 2") else " loaded",
                       ". It takes a few seconds to start and to compile the model."), notes)
    },
    name = "mvp_open_in_app",
    description = paste("Open the MVPapp Shiny app in the user's browser with a result already loaded (model, parameters,",
                        "dosing, sampling, population settings, optional observed data), so the user can carry on by hand.",
                        "A second result becomes Model 2."),
    arguments = list(result_id = t("Result id of an mvp_simulate result (Model 1)"),
                     result_id_2 = opt_t("Optional second result (Model 2)"),
                     data_file = opt_t("Optional CSV of observed data to load in the app"),
                     data_y = opt_t("Observed column (default DV)"))
  )

  tools$guide <- ellmer::tool(
    function() paste(readLines(system.file("ai", "SKILL.md", package = "MVPapp"), warn = FALSE), collapse = "\n"),
    name = "mvp_guide",
    description = paste("MVPapp's guide for assistants: how to turn a request into these tools, what to check and which",
                        "assumptions to state. Read it once before your first simulation if you have not seen it.")
  )

  unname(tools)
}

#' @rdname mvp_mcp_tools
#' @export
mvp_mcp_server <- function(output_dir = file.path(tempdir(), "mvp-mcp"), prompts_path = NULL, max_retries = 3, ...) {
  rlang::check_installed(c("mcptools", "ellmer"), reason = "to run the MCP server.")
  args <- list(tools = mvp_mcp_tools(output_dir, prompts_path = prompts_path, max_retries = max_retries), ...)
  # serve only MVPapp's tools (older mcptools versions have no `session_tools`)
  if ("session_tools" %in% names(formals(mcptools::mcp_server)) && is.null(args$session_tools)) args$session_tools <- FALSE
  do.call(mcptools::mcp_server, args)
}

#' Set up MVPapp's MCP server in Claude
#'
#' Gives the settings that connect Claude Desktop or Claude Code to MVPapp's
#' MCP server, with the full path of this computer's `Rscript`, and can add
#' them to Claude Desktop's configuration file for you.
#'
#' @param output_dir Folder for the files the tools write (plots, data,
#'   bundles). Created if needed when the server writes its first file.
#' @param install If `TRUE`, add (or update) the `mvpapp` server in Claude
#'   Desktop's configuration file, keeping its other settings. Restart Claude
#'   Desktop afterwards. Needs the 'jsonlite' package.
#' @param config_file Claude Desktop's configuration file (default: its usual
#'   place on Windows and macOS).
#'
#' @details The easiest way to get the server and the assistant guide
#'   together is the MVPapp plugin: in Claude, Customize > Plugins > Add >
#'   Add marketplace, `stevechoy/MVPapp`; in Claude Code,
#'   `claude plugin marketplace add stevechoy/MVPapp` then
#'   `claude plugin install mvpapp@mvpapp`. Use this function when you set up
#'   the server by hand, or to find the `Rscript` path the plugin asks for.
#'
#' @returns Invisibly, a list with `rscript`, `desktop_json` (the
#'   `mcpServers` entry for Claude Desktop), `claude_code` (the command for
#'   Claude Code) and `config_file`. The settings are also printed.
#' @seealso [mvp_mcp_server()]
#' @examples
#' cfg <- mvp_mcp_config(output_dir = "~/MVP-outputs")
#' @export
mvp_mcp_config <- function(output_dir = "~/MVP-outputs", install = FALSE, config_file = NULL) {
  rscript <- normalizePath(file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript"),
                           winslash = "/", mustWork = FALSE)
  out_dir <- gsub("\\\\", "/", output_dir)
  call    <- paste0("MVPapp::mvp_mcp_server(output_dir = '", out_dir, "')")
  esc     <- function(x) gsub("\"", "\\\\\"", x, fixed = FALSE)
  desktop_json <- paste0('{\n  "mcpServers": {\n    "mvpapp": {\n      "command": "', esc(rscript), '",\n',
                         '      "args": ["-e", "', esc(call), '"]\n    }\n  }\n}')
  claude_code <- paste0('claude mcp add mvpapp -- "', rscript, '" -e "', call, '"')
  config_file <- config_file %||% claude_desktop_config_path()
  cat("Rscript on this computer:\n  ", rscript, "\n\n", sep = "")
  cat("Claude Desktop (", config_file %||% "claude_desktop_config.json", "):\n", desktop_json, "\n\n", sep = "")
  cat("Claude Code (in a terminal):\n  ", claude_code, "\n", sep = "")
  if (isTRUE(install)) {
    rlang::check_installed("jsonlite", reason = "to update Claude Desktop's configuration file.")
    if (is.null(config_file)) stop("Give `config_file`: Claude Desktop's configuration file was not found.", call. = FALSE)
    cfg <- if (file.exists(config_file)) jsonlite::read_json(config_file) else list()
    cfg$mcpServers$mvpapp <- list(command = rscript, args = list("-e", call))
    dir.create(dirname(config_file), recursive = TRUE, showWarnings = FALSE)
    jsonlite::write_json(cfg, config_file, auto_unbox = TRUE, pretty = TRUE)
    cat("\nAdded the mvpapp server to ", config_file, ". Restart Claude Desktop to use it.\n", sep = "")
  }
  invisible(list(rscript = rscript, desktop_json = desktop_json, claude_code = claude_code, config_file = config_file))
}

claude_desktop_config_path <- function() {
  sys <- Sys.info()[["sysname"]]
  if (identical(sys, "Windows")) {
    appdata <- Sys.getenv("APPDATA")
    if (nzchar(appdata)) return(file.path(appdata, "Claude", "claude_desktop_config.json"))
  } else if (identical(sys, "Darwin")) {
    return(path.expand("~/Library/Application Support/Claude/claude_desktop_config.json"))
  }
  NULL
}
