# From R (or an AI assistant) to the app: a session file with a scripted
# simulation's model, dosing, sampling and population, loaded by the app's
# "Load Session" code, so the user can carry on by hand.

# The model as the app's editor holds it
app_editor_text <- function(mod, m) {
  code <- paste(mod@code, collapse = "\n")
  paste0(code_preamble, "\"", escape_editor_string(code), "\"",
         "\nmodel_object <- mrgsolve::mcode('Model-", m, "-", new_model_suffix(), "', model_code, recover = TRUE)",
         code_postamble)
}

# Dosing rows (from the event table) as the app's five regimens
app_regimens <- function(sim) {
  ev <- as.data.frame(sim$events)
  ev <- ev[ev$amt > 0, , drop = FALSE]
  ev$amt <- ev$amt / (sim$settings$mw$conversion %||% 1) # the app converts the doses itself
  if (nrow(ev) > 5) {
    warning("The app has 5 dosing regimens; only the first 5 of ", nrow(ev), " are passed on.", call. = FALSE)
    ev <- ev[1:5, , drop = FALSE]
  }
  addl <- if ("addl" %in% names(ev)) ev$addl else rep(0, nrow(ev))
  ii   <- if ("ii" %in% names(ev)) ev$ii else rep(0, nrow(ev))
  tinf <- if ("tinf" %in% names(ev)) ev$tinf else rep(0, nrow(ev))
  data.frame(amt = ev$amt, start = ev$time, n = addl + 1, ii = ifelse(addl > 0, ii, 24), tinf = tinf,
             cmt = as.character(ev$cmt), stringsAsFactors = FALSE)
}

app_cov_dist <- c(normal = "Normal", lognormal = "Log-Normal", uniform = "Uniform", binary = "Binary Categorical")

# An app session (as the app's "Save Session" writes it) from one or two scripted simulations:
# model code and parameters, dosing, sampling, population and variability settings, observed data and targets
app_session_state <- function(sims, observed = NULL, target = NULL, target_time = NULL) {
  state <- list(version = mvp_version(), saved_at = Sys.time(), model = list(), data = list(), dosing = list(),
                sim = list(), psa = list(), variability = list(), settings = list(), extras = list())
  notes <- character(0)
  times <- sims[[1]]$times
  for (m in seq_along(sims)) {
    x   <- sims[[m]]
    sfx <- if (m == 2) "_2" else ""
    state$model[[paste0("model_input", if (m == 2) "2")]] <- app_editor_text(x$model, m)
    state$model[[paste0("model_select", if (m == 2) "2")]] <- "Blank Template"

    regs <- app_regimens(x)
    for (i in 1:5) {
      has <- i <= nrow(regs)
      state$dosing[[paste0("amt", i, sfx)]]        <- if (has) regs$amt[i] else 0
      state$dosing[[paste0("delay_time", i, sfx)]] <- if (has) regs$start[i] else 0
      state$dosing[[paste0("total", i, sfx)]]      <- if (has) regs$n[i] else 1
      state$dosing[[paste0("ii", i, sfx)]]         <- if (has) regs$ii[i] else 24
      state$dosing[[paste0("tinf", i, sfx)]]       <- if (has) regs$tinf[i] else 0
      if (has) state$dosing[[paste0("cmt", i, "_model_", m)]] <- regs$cmt[i]
    }
    s <- x$settings
    state$dosing[[paste0("wt_based_dosing_checkbox", sfx)]] <- isTRUE(s$wt_based_dosing)
    state$dosing[[paste0("wt_based_dosing_name", sfx)]]     <- s$wt_name %||% "WT"
    state$dosing[[paste0("model_dur_checkbox", sfx)]]       <- isTRUE(s$model_dur)
    state$dosing[[paste0("model_rate_checkbox", sfx)]]      <- isTRUE(s$model_rate)
    state$dosing[[paste0("mw_checkbox", sfx)]]              <- !is.null(s$mw$mw)
    if (!is.null(s$mw$mw)) {
      state$dosing[[paste0("mw", sfx)]]           <- s$mw$mw
      state$dosing[[paste0("multi_factor", sfx)]] <- s$mw$mw_factor
    }
    state$sim[[if (m == 2) "yaxis_name_model_2" else "yaxis_name"]] <- default_output(x, NULL)
    state$sim[[paste0("show_model_", m)]] <- TRUE

    # parameter values and variability as used in R
    state$extras[[paste0("param_values_model_", m)]] <- as.list(mrgsolve::param(x$model))
    if (length(as.matrix(mrgsolve::omat(x$model)))) {
      state$extras[[paste0("omega_model_", m)]] <- extract_matrix(x$model, "omega")
    }
    if (length(as.matrix(mrgsolve::smat(x$model)))) {
      state$extras[[paste0("sigma_model_", m)]] <- extract_matrix(x$model, "sigma")
    }

    # population, as the app's Variability page samples it
    v <- function(id) paste0(id, "_model_", m)
    if (identical(x$type, "population")) {
      how <- attr(x$population, "mvp_population")
      state$variability[[v("n_subj")]] <- nrow(x$population)
      state$variability[[v("seed_number")]] <- how$seed %||% s$seed
      if (is.null(how)) {
        if (ncol(x$population) > 1) {
          notes <- c(notes, paste0("Model ", m, ": the population's covariates were not made with mvp_population(), ",
                                   "so the app will sample its own."))
        }
        state$variability[[v("db")]] <- "None"
      } else {
        state$variability[[v("db")]]       <- how$db
        state$variability[[v("age_db")]]   <- how$age
        state$variability[[v("wt_db")]]    <- how$wt
        state$variability[[v("bmi_db")]]   <- how$bmi
        state$variability[[v("males_db")]] <- 100 * how$prop_male
        covs <- how$covariates
        if (length(covs) > 3) {
          notes <- c(notes, paste0("Model ", m, ": the app has 3 custom covariates; only the first 3 are passed on."))
        }
        for (i in seq_len(min(3, length(covs)))) {
          cv <- covs[[i]]
          state$variability[[paste0("custom_cov_", i, "_model_", m)]] <- names(covs)[i]
          state$variability[[paste0("custom_cov_", i, "_dist_model_", m)]] <- app_cov_dist[[cv$dist]]
          # the app's inputs for this distribution, e.g. custom_cov_1_mean_model_1
          values <- switch(cv$dist,
                           normal    = list(mean = cv$mean, sd = cv$sd),
                           lognormal = list(meanlog = cv$gmean, sdlog = cv$gsd),
                           uniform   = list(min = cv$min, max = cv$max),
                           binary    = list(catprop = cv$percent, catvalue1 = cv$values[1], catvalue2 = cv$values[2]))
          for (field in names(values)) {
            state$settings[[paste0("custom_cov_", i, "_", field, "_model_", m)]] <- values[[field]]
          }
        }
        if (length(how$data_columns)) {
          notes <- c(notes, paste0("Model ", m, ": covariates taken from a dataset (",
                                   paste(how$data_columns, collapse = ", "), ") are not passed on."))
        }
      }
      if (!identical(how$seed %||% s$seed, s$seed)) {
        notes <- c(notes, paste0("Model ", m, ": the app uses one seed for sampling subjects and for variability, ",
                                 "so its random effects differ from the R simulation (seed ", s$seed, ")."))
      }
    }
  }

  # sampling (shared by both models in the app)
  t_pos <- times[times > 0]
  step  <- if (length(t_pos) > 1) t_pos[2] - t_pos[1] else NA
  regular <- !is.na(step) && isTRUE(all.equal(t_pos, seq(step, by = step, length.out = length(t_pos))))
  state$sim$tgrid_max <- max(times)
  state$sim$delta <- if (regular) step else max(times)
  state$sim$add_time_zero <- 0 %in% times
  state$sim$custom_sampling_time_cb <- !regular
  if (!regular) state$sim$custom_sampling_time_text <- paste(t_pos, collapse = ", ")
  state$sim$time_unit <- as.character(sims[[1]]$settings$divide_by)

  if (!is.null(observed)) {
    state$data$uploaded_data <- observed$data
    state$sim$combine_nmdata <- TRUE
    state$sim$nonmem_y_axis  <- observed$y
    state$variability$combine_nmdata_iiv <- TRUE
    if (!is.null(observed$cmt)) state$sim$filter_cmt <- as.character(observed$cmt)
  }
  # target lines (Variability page's threshold calculations)
  if (!is.null(target)) {
    state$variability$y_value_threshold <- target
    state$variability$show_y_intercept_threshold <- TRUE
  }
  if (!is.null(target_time)) {
    state$variability$x_value_threshold <- as.character(target_time)
    state$variability$show_x_intercept_threshold <- TRUE
  }
  list(state = state, notes = notes)
}

#' Open a simulation in the app
#'
#' Opens MVPapp with a scripted simulation already loaded, so you can carry on
#' in the app: the model code and parameter values, OMEGA and SIGMA, dosing,
#' sampling, the population settings and, optionally, observed data. A second
#' simulation becomes the app's Model 2. `mvp_save_session()` writes the same
#' as a session file for the app's "Load Session" button.
#'
#' @param x A result of [mvp_simulate()] (Model 1).
#' @param x2 Optional second result (Model 2).
#' @param observed Optional observed data, loaded as the app's dataset and
#'   overlaid on the simulation plots: [mvp_observed()] (its `y` and `cmt`), or
#'   a data frame.
#' @param target,target_time Optional target value and time, shown in the
#'   app's threshold calculations (Variability page).
#' @param file Path of the session file (`.rds`) to write.
#' @param background If `TRUE`, start the app in a separate R process and
#'   return at once (used by the MCP tools); if `FALSE` (default), run it in
#'   this session, like [run_mvp()].
#' @param ... Passed to [run_mvp()], e.g. `insert_watermark = FALSE`.
#'
#' @details The app has 5 dosing regimens and 3 custom covariates per model;
#'   anything beyond that is left out, with a warning. Populations made with
#'   [mvp_population()] are sampled again by the app with the same settings
#'   and seed.
#'
#' @returns `mvp_save_session()`: invisibly, `file`. `mvp_open_in_app()`: with
#'   `background = TRUE`, invisibly the app's address, with attribute `started`
#'   (`TRUE` once the app answers; it waits up to 30 seconds, and warns, with
#'   the app's output where it can be read, if it does not); otherwise runs the
#'   app.
#' @seealso [run_mvp()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   sim <- mvp_simulate(mvp_model("1cmt"), dose = mvp_dose(100, ii = 24, n = 7),
#'                       times = mvp_times(168))
#'   mvp_open_in_app(sim)
#' }
#' }
#' @export
mvp_open_in_app <- function(x, x2 = NULL, observed = NULL, target = NULL,
                            target_time = NULL, background = FALSE, ...) {
  file <- tempfile("mvp_session_", fileext = ".rds")
  mvp_save_session(x, file, x2 = x2, observed = observed,
                   target = target, target_time = target_time)
  if (!background) return(run_mvp(session_file = file, ...))
  extra <- list(...)
  port <- extra$port %||% free_port()
  args <- c(list(session_file = file, port = port, launch.browser = TRUE), extra[setdiff(names(extra), "port")])
  args_txt <- paste(vapply(names(args), function(nm) paste0(nm, " = ", deparse(args[[nm]], width.cutoff = 500L)),
                           character(1)), collapse = ", ")
  rscript <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
  log <- tempfile("mvp_app_", fileext = ".log")
  # The app's input is connected to nothing: on Windows, an app that inherits the input of the MCP server (or of
  # its helper session), which another thread is reading, hangs as soon as anything checks that input (#95)
  null_input <- if (.Platform$OS.type == "windows") "NUL" else "/dev/null"
  in_helper(function(rscript, expr, log, null_input) {
    system2(rscript, c("-e", shQuote(expr)), wait = FALSE, stdout = log, stderr = log, stdin = null_input)
  }, list(rscript = rscript, expr = paste0("MVPapp::run_mvp(", args_txt, ")"), log = log, null_input = null_input))
  url <- paste0("http://127.0.0.1:", port)
  started <- wait_for_app(port, app_start_timeout)
  if (started) {
    message("MVPapp is running at ", url, " (it opens in your browser).")
  } else {
    warning("MVPapp did not answer at ", url, " within ", app_start_timeout, " seconds. It may still be starting. ",
            "Its output is logged in ", log, log_tail(log), call. = FALSE)
  }
  invisible(structure(url, started = started))
}

app_start_timeout <- 30

# TRUE once something answers on the local port, FALSE after `secs` seconds
wait_for_app <- function(port, secs) {
  end <- Sys.time() + secs
  repeat {
    con <- suppressWarnings(tryCatch(socketConnection("127.0.0.1", port, open = "r+", timeout = 1),
                                     error = function(e) NULL))
    if (!is.null(con)) {
      close(con)
      return(TRUE)
    }
    if (Sys.time() >= end) return(FALSE)
    Sys.sleep(0.5)
  }
}

# The last lines of the app's log, if it can be read (Windows locks it while the app's process runs)
log_tail <- function(log, n = 15) {
  txt <- tryCatch(readLines(log, warn = FALSE), error = function(e) NULL, warning = function(w) NULL)
  if (!length(txt)) return(".")
  paste0(":\n", paste(utils::tail(txt, n), collapse = "\n"))
}

# A free local port for the app
free_port <- function() {
  for (p in with_preserved_seed(sample(3838:9999, 50))) {
    con <- tryCatch(serverSocket(p), error = function(e) NULL)
    if (!is.null(con)) {
      close(con)
      return(p)
    }
  }
  stop("No free port found for the app.", call. = FALSE)
}

#' @rdname mvp_open_in_app
#' @export
mvp_save_session <- function(x, file, x2 = NULL, observed = NULL,
                             target = NULL, target_time = NULL) {
  sims <- Filter(Negate(is.null), list(x, x2))
  if (!all(vapply(sims, function(s) inherits(s, "mvp_sim") && s$type %in% c("typical", "population"), logical(1)))) {
    stop("`x` (and `x2`) must be results of mvp_simulate().", call. = FALSE)
  }
  if (missing(file)) file <- NULL
  check_file_path(file, "the .rds file to write", ext = NULL)
  if (length(sims) == 2 && !identical(sims[[1]]$times, sims[[2]]$times)) {
    warning("The app samples both models at the same times; Model 1's sampling times are used.", call. = FALSE)
  }
  check_number(target_time, "target_time", "one time (model time units)", null_ok = TRUE)
  if (!is.null(target_time) && !target_time %in% sims[[1]]$times) {
    stop("`target_time` must be one of the sampling times (the app picks it from them).", call. = FALSE)
  }
  res <- app_session_state(sims, as_observed(observed), target, target_time)
  for (n in res$notes) message(n)
  saveRDS(res$state, file)
  invisible(file)
}
