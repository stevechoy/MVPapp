# Comparing simulations (the app's Model 1 vs Model 2) and target attainment
# (the app's "Threshold Calculations")

compare_colors <- function(n) {
  base <- c(model_1_color, model_2_color, "#1B9E77", "#D95F02", "#E7298A", "#66A61E", "#E6AB02", "#A6761D")
  if (n <= length(base)) base[seq_len(n)] else grDevices::hcl.colors(n, "Dark 3")
}

# Simulations to compare: a named list, names from the arguments or "Model 1", ...
as_sim_list <- function(...) {
  sims <- list(...)
  if (length(sims) == 1 && is.list(sims[[1]]) && !inherits(sims[[1]], "mvp_sim")) sims <- sims[[1]]
  if (length(sims) < 1 || !all(vapply(sims, inherits, logical(1), "mvp_sim"))) {
    stop("Give results of mvp_simulate() to compare, e.g. mvp_compare(sim_50mg, sim_100mg).", call. = FALSE)
  }
  types <- vapply(sims, function(x) x$type, character(1))
  if (!all(types %in% c("typical", "population"))) {
    stop("Only results of mvp_simulate() (typical subject or population) can be compared.", call. = FALSE)
  }
  nm <- names(sims)
  if (is.null(nm)) nm <- rep("", length(sims))
  nm[!nzchar(nm)] <- paste("Model", seq_along(sims))[!nzchar(nm)]
  if (anyDuplicated(nm)) stop("Give each simulation a different name.", call. = FALSE)
  names(sims) <- nm
  sims
}

#' Compare simulations
#'
#' Compares two or more simulations, as the app does for Model 1 and Model 2:
#' profiles overlaid in one plot (Simulation and Variability pages), box plots
#' of an exposure metric (the Variability page's "Exposure Box Plots"), or a
#' table of exposure metrics. Use it to compare doses, regimens, populations
#' or models.
#'
#' @param ... Results of [mvp_simulate()] to compare, named as they should
#'   appear (e.g. `"50 mg" = sim_50, "100 mg" = sim_100`), or one named list.
#' @param var Output to compare (default: each model's first output). Give a
#'   vector to use a different output for each simulation.
#' @param type `"profile"` (default), `"exposure"` (box plots) or `"table"`.
#' @param metric Exposure metric for `type = "exposure"`: `"AUC"`, `"Cmax"`,
#'   `"Cmin"`, `"Cavg"`, `"Clast"`, `"Tmax"` or `"Tmin"`.
#' @param start,end Time window of the exposure metrics (model time units).
#' @param interval Population profiles: quantiles of the prediction interval.
#' @param log_y,log_x Log scale for the profile plot axes.
#' @param window Profile plot: the part of the x axis shown, `c(start, end)`.
#' @param target Optional value drawn as a dashed horizontal line (e.g. a
#'   target concentration).
#' @param target_time Optional time drawn as a dashed vertical line.
#' @param observed Optional observed data overlaid on the profile plot:
#'   [mvp_observed()] (its `color` and `median_by` are not used here), or a
#'   data frame.
#' @param title,xlab,ylab Plot title and axis labels.
#' @param show_stats Exposure box plots: label the statistics, as in the app.
#'
#' @returns A ggplot object, or for `type = "table"` a data frame with the
#'   median, mean, 5th and 95th percentiles of each metric per simulation.
#' @seealso [mvp_simulate()], [mvp_target()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   mod <- mvp_model("1cmt")
#'   tt  <- mvp_times(168)
#'   low  <- mvp_simulate(mod, dose = mvp_dose(50, ii = 24, n = 7), times = tt, population = 100)
#'   high <- mvp_simulate(mod, dose = mvp_dose(100, ii = 24, n = 7), times = tt, population = 100)
#'   mvp_compare("50 mg" = low, "100 mg" = high)
#'   mvp_compare("50 mg" = low, "100 mg" = high, type = "exposure", metric = "Cmin",
#'               start = 144, end = 168)
#' }
#' }
#' @export
mvp_compare <- function(..., var = NULL, type = c("profile", "exposure", "table"), metric = "AUC", start = NULL,
                        end = NULL, interval = c(0.025, 0.975), log_y = FALSE, log_x = FALSE, window = NULL,
                        target = NULL, target_time = NULL, observed = NULL, title = NULL, xlab = NULL, ylab = NULL,
                        show_stats = TRUE) {
  type <- match.arg(type)
  sims <- as_sim_list(...)
  vars <- if (is.null(var)) rep(list(NULL), length(sims)) else rep_len(as.list(var), length(sims))
  vars <- Map(default_output, sims, vars)
  metrics <- c("AUC", "Cmax", "Cmin", "Cavg", "Clast", "Tmax", "Tmin")

  if (type %in% c("exposure", "table")) {
    ex <- do.call(rbind, Map(function(x, v, nm) {
      e <- mvp_exposures(x, v, start = start, end = end)
      data.frame(MODEL = nm, e[c("ID", metrics)], stringsAsFactors = FALSE)
    }, sims, vars, names(sims)))
    if (type == "table") {
      return(do.call(rbind, lapply(names(sims), function(nm) {
        d <- ex[ex$MODEL == nm, , drop = FALSE]
        do.call(rbind, lapply(metrics, function(m) {
          v <- d[[m]]
          data.frame(simulation = nm, metric = m, median = stats::median(v, na.rm = TRUE), mean = mean(v, na.rm = TRUE),
                     p05 = unname(stats::quantile(v, 0.05, na.rm = TRUE)),
                     p95 = unname(stats::quantile(v, 0.95, na.rm = TRUE)), n = sum(!is.na(v)), stringsAsFactors = FALSE)
        }))
      })))
    }
    if (!metric %in% metrics) stop("`metric` must be one of ", paste(metrics, collapse = ", "), ".", call. = FALSE)
    cols <- stats::setNames(compare_colors(length(sims)), names(sims))
    # the app's exposure box plot (two models); more simulations get their own colours
    p <- plot_iiv_exp_data(input_dataset = ex, yvar = metric, ylab = ylab %||% metric,
                           model_1_name = names(sims)[1], model_2_name = names(sims)[min(2, length(sims))],
                           model_1_color = cols[1], model_2_color = cols[min(2, length(sims))],
                           show_stats = show_stats, title = title %||% "")
    if (length(sims) > 2) p <- suppressMessages(p + ggplot2::scale_fill_manual(values = cols))
    return(p)
  }

  # profiles: one colour per simulation, a legend with the names
  check_window(window)
  divide_by <- sims[[1]]$settings$divide_by
  if (!all(vapply(sims, function(x) identical(x$settings$divide_by, divide_by), logical(1)))) {
    stop("Use the same `time_unit` for the simulations you compare.", call. = FALSE)
  }
  cols <- stats::setNames(compare_colors(length(sims)), names(sims))
  layers <- Map(function(x, v, nm) {
    d <- as.data.frame(x$data)
    d$.y <- d[[v]]
    d$.sim <- nm
    if (x$type == "population") {
      q <- quantile_output(d, yvar = ".y", lower_quartile = interval[1], upper_quartile = interval[2])
      q <- q[!duplicated(q$TIME), c("TIME", "TIMEADJ", "median_yvar", "lower_yvar", "upper_yvar")]
      q$.sim <- nm
      list(ribbon = q, line = data.frame(TIMEADJ = q$TIMEADJ, .y = q$median_yvar, ID = 1, .sim = nm))
    } else {
      list(ribbon = NULL, line = d[c("TIMEADJ", ".y", "ID", ".sim")])
    }
  }, sims, vars, names(sims))
  lines   <- do.call(rbind, lapply(layers, `[[`, "line"))
  ribbons <- do.call(rbind, lapply(layers, `[[`, "ribbon"))
  lines$.sim <- factor(lines$.sim, levels = names(sims))
  ob  <- as_observed(observed)
  obs <- observed_for_plot(ob, divide_by)
  check_number(target_time, "target_time", "one time (model time units)", null_ok = TRUE)
  p <- ggplot2::ggplot() %>%
    add_observed_layers(obs, "TIMEADJ", ob$y %||% "DV", show_points = isTRUE(ob$points),
                        show_median = isTRUE(ob$median))
  if (!is.null(target_time)) {
    p <- p + ggplot2::geom_vline(xintercept = target_time / divide_by, linetype = "longdash", alpha = 0.5)
  }
  if (!is.null(ribbons)) {
    ribbons$.sim <- factor(ribbons$.sim, levels = names(sims))
    p <- p + ggplot2::geom_ribbon(data = ribbons, ggplot2::aes(x = .data$TIMEADJ, ymin = .data$lower_yvar,
                                                               ymax = .data$upper_yvar, fill = .data$.sim),
                                  alpha = 0.3, inherit.aes = FALSE) +
      ggplot2::scale_fill_manual(values = cols, name = NULL)
  }
  p <- p + ggplot2::geom_line(data = lines, ggplot2::aes(x = .data$TIMEADJ, y = .data$.y, color = .data$.sim,
                                                         group = interaction(.data$.sim, .data$ID)),
                              linewidth = if (is.null(ribbons)) 0.8 else 1.1, inherit.aes = FALSE) +
    ggplot2::scale_color_manual(values = cols, name = NULL)
  if (!is.null(target)) p <- p + ggplot2::geom_hline(yintercept = target, linetype = "longdash", alpha = 0.5)
  xlab <- xlab %||% sims[[1]]$settings$time_label
  if (!log_x) p <- smart_x_axis(p, xlabel = xlab, max_x = max(lines$TIMEADJ))
  p <- add_log_axes(p, logx = log_x, logy = log_y) +
    ggplot2::theme_bw() +
    ggplot2::labs(x = xlab, y = ylab %||% paste(unique(unlist(vars)), collapse = " / ")) +
    ggplot2::ggtitle(title) +
    ggplot2::theme(legend.position = "right")
  if (!is.null(window)) p <- p + ggplot2::coord_cartesian(xlim = window / divide_by)
  p
}

#' Target attainment
#'
#' The percentage of subjects above (or below) a target, as the app's
#' "Threshold Calculations" on the Variability page: at given times (e.g. the
#' trough before the next dose), or for an exposure metric in a time window
#' (e.g. Cmin over the last dosing interval).
#'
#' @param x A result of [mvp_simulate()] (usually a population), or several to
#'   compare, as a named list.
#' @param target The target value (in the output's units).
#' @param var Output (default: the model's first output).
#' @param at Times (model time units) at which to count subjects above the
#'   target. They must be sampling times.
#' @param metric Instead of `at`: an exposure metric (`"Cmin"`, `"Cmax"`,
#'   `"Cavg"`, `"AUC"`, `"Clast"`) computed in `[start, end]`.
#' @param start,end Time window for `metric` (default: the whole simulation).
#' @param above `TRUE` (default) counts values above the target (as the app,
#'   strictly greater); `FALSE` counts values below it.
#'
#' @returns A data frame with one row per time (or for the metric) and
#'   simulation: `n_above` (or `n_below`), `n` and `percent`.
#' @seealso [mvp_plot()] (`target` draws the line), [mvp_compare()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   sim <- mvp_simulate(mvp_model("1cmt"), dose = mvp_dose(100, ii = 24, n = 7),
#'                       times = mvp_times(168), population = 200)
#'   mvp_target(sim, target = 1, at = c(144, 168))                  # above 1 at these times
#'   mvp_target(sim, target = 1, metric = "Cmin", start = 144, end = 168)
#' }
#' }
#' @export
mvp_target <- function(x, target, var = NULL, at = NULL, metric = NULL, start = NULL, end = NULL, above = TRUE) {
  sims <- if (inherits(x, "mvp_sim")) list(x) else as_sim_list(x)
  if (is.null(names(sims))) names(sims) <- "Simulation"
  check_number(target, "target")
  for (s in sims) default_output(s, var) # an unknown `var` is reported first
  if (is.null(at) == is.null(metric)) stop("Give either `at` (times) or `metric`.", call. = FALSE)
  rows <- lapply(names(sims), function(nm) {
    s <- sims[[nm]]
    v <- default_output(s, var)
    if (!is.null(metric)) {
      ex <- mvp_exposures(s, v, start = start, end = end)
      if (!metric %in% names(ex)) stop("`metric` must be one of Cmin, Cmax, Cavg, AUC, Clast.", call. = FALSE)
      hit <- if (above) ex[[metric]] > target else ex[[metric]] < target
      window <- paste0("[", start %||% min(s$data$TIME), ", ", end %||% max(s$data$TIME), "]")
      return(data.frame(simulation = nm, output = v, metric = metric, window = window, target = target,
                        n_meeting = sum(hit, na.rm = TRUE), n = nrow(ex),
                        percent = round(100 * mean(hit, na.rm = TRUE), 1), stringsAsFactors = FALSE))
    }
    sampled <- sampled_times(s$data)
    off <- at[!vapply(at, function(t) any(abs(sampled - t) < 1e-8), logical(1))]
    if (length(off)) {
      nearest <- vapply(off, function(t) sampled[which.min(abs(sampled - t))], numeric(1))
      stop("Time(s) ", paste(off, collapse = ", "), " are not sampling times. Nearest sampled: ",
           paste(nearest, collapse = ", "), ".", call. = FALSE)
    }
    do.call(rbind, lapply(at, function(t) {
      t_exact <- sampled[which.min(abs(sampled - t))]
      n_all <- length(unique(s$data$ID))
      n_hit <- if (above) {
        pct_above_y_at_x(TRUE, s$data, y_name = v, y_value = target, x_name = "TIME", x_value = t_exact,
                         return_number_ids = TRUE)
      } else {
        d <- obs_only(s$data)
        length(unique(d$ID[d[[v]] < target & d$TIME == t_exact]))
      }
      data.frame(simulation = nm, output = v, time = t_exact, target = target, n_meeting = n_hit, n = n_all,
                 percent = round(100 * n_hit / n_all, 1), stringsAsFactors = FALSE)
    }))
  })
  out <- do.call(rbind, rows)
  names(out)[names(out) == "n_meeting"] <- if (above) "n_above" else "n_below"
  rownames(out) <- NULL
  out
}

#-------------------------------------------------------------------------------
# One reproducible bundle for several simulations (a comparison)
#-------------------------------------------------------------------------------

# Values as R code for the generated script
r_code <- function(x) if (is.null(x)) "NULL" else paste(deparse(x, width.cutoff = 500L), collapse = "")

# What differs between the simulations, for the README
describe_differences <- function(sims) {
  lines <- character()
  dose_txt <- function(x) {
    d <- x$dose
    if (is.null(d) || !nrow(d)) return("events table given directly")
    one_row <- function(r) {
      paste0(trimws(r[["amt"]]), " x", trimws(r[["n"]]),
             if (as.numeric(r[["n"]]) > 1) paste0(" every ", trimws(r[["ii"]])),
             " from t = ", trimws(r[["start"]]),
             if (!is.na(r[["cmt"]])) paste0(" into ", r[["cmt"]]),
             if (as.numeric(r[["tinf"]]) > 0) paste0(" (infusion ", trimws(r[["tinf"]]), ")"))
    }
    paste(apply(d, 1, one_row), collapse = "; ")
  }
  params <- lapply(sims, function(x) unlist(as.list(mrgsolve::param(x$model))))
  all_p  <- unique(unlist(lapply(params, names)))
  value_in <- function(v, p) if (p %in% names(v)) v[[p]] else NA_real_
  differs  <- function(p) length(unique(vapply(params, value_in, 0, p = p))) > 1
  diff_p   <- all_p[vapply(all_p, differs, logical(1))]
  # the model code without its generated model name
  model_code <- function(x) gsub("Model-[0-9]+-[A-Za-z0-9]+|mvp_[A-Za-z0-9_]+", "", x$model@code)
  same_model <- length(unique(lapply(sims, model_code))) == 1
  for (nm in names(sims)) {
    x <- sims[[nm]]
    who <- if (x$type == "population") paste0(nrow(x$population), " subjects") else "typical subject"
    own_p <- if (length(diff_p)) paste0("; ", paste0(diff_p, " = ", signif(params[[nm]][diff_p], 4), collapse = ", "))
    lines <- c(lines, paste0("- ", nm, ": ", who, "; dosing: ", dose_txt(x), own_p))
  }
  same_pop   <- length(unique(lapply(sims, function(x) x$population))) == 1
  same_times <- length(unique(lapply(sims, function(x) x$times))) == 1
  same_seed  <- length(unique(vapply(sims, function(x) x$settings$seed, 0))) == 1
  c(lines, "",
    paste0("Model code: ",
           if (same_model) "the same for all." else "differs between the simulations (see each model.cpp)."),
    if (length(diff_p)) paste0("Parameters that differ: ", paste(diff_p, collapse = ", "), ".")
    else "Parameter values: the same for all.",
    paste0("Virtual subjects: ",
           if (same_pop) "the same for all (same covariates)." else "differ between the simulations."),
    paste0("Variability seed: ", if (same_seed) "the same for all" else "differs", "; sampling times: ",
           if (same_times) "the same for all" else "differ", "."))
}

# mvp_bundle() for several simulations: one standalone R script that reruns and compares them
bundle_comparison <- function(x, file, var = NULL, start = NULL, end = NULL, target = NULL, at = NULL) {
  # Check the simulations and the output to compare
  sims <- as_sim_list(x)
  if (length(sims) < 2) {
    stop("Give at least two simulations for a comparison bundle (or one mvp_sim for a single bundle).", call. = FALSE)
  }
  if (missing(file)) file <- NULL
  check_file_path(file)
  var <- var %||% default_output(sims[[1]], NULL)
  for (nm in names(sims)) {
    if (!var %in% names(sims[[nm]]$data)) stop("`", var, "` is not an output of '", nm, "'.", call. = FALSE)
  }
  if (!is.null(target) && is.null(at)) at <- max(sims[[1]]$times)

  # Each simulation's own standalone bundle, unpacked into a folder named after it
  stage <- tempfile("mvp_compare_bundle")
  dir.create(stage)
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)
  folders <- paste0(seq_along(sims), "_", gsub("^_|_$", "", gsub("[^A-Za-z0-9]+", "_", names(sims))))
  for (i in seq_along(sims)) {
    zip_i <- file.path(stage, paste0(folders[i], ".zip"))
    mvp_bundle(sims[[i]], zip_i)
    zip::unzip(zip_i, exdir = file.path(stage, folders[i]))
    unlink(zip_i)
  }

  # compare.R: reruns every folder's simulation and redraws the comparison (the generated code is commented)
  divide_by  <- sims[[1]]$settings$divide_by %||% 1
  time_label <- sims[[1]]$settings$time_label %||% "Time"
  script <- c(
    "# compare.R - reproduces the comparison of the simulations in this bundle (made with MVPapp).",
    "# Each folder holds a standalone simulation (model.cpp + simulation.R); this script runs them",
    "# and puts the results together. Needs mrgsolve, dplyr and ggplot2. Run it from this folder:",
    "#   source('compare.R')",
    "",
    "library(dplyr)",
    "library(ggplot2)",
    "",
    "## Settings (edit freely) ------------------------------------------------------",
    paste0("simulations <- ", r_code(stats::setNames(folders, names(sims))), "  # label = folder"),
    paste0("yvar        <- ", r_code(var), "         # output to compare"),
    paste0("start       <- ", r_code(start %||% -Inf), "  # exposure window (model time units)"),
    paste0("end         <- ", r_code(end %||% Inf)),
    paste0("target      <- ", r_code(target), "  # NULL: no target"),
    paste0("target_at   <- ", r_code(at), "  # times at which to count subjects above the target"),
    paste0("divide_by   <- ", r_code(divide_by), "  # plot time unit: model time / divide_by"),
    paste0("time_label  <- ", r_code(time_label)),
    "",
    "## Run each simulation in its own folder (its plot is not printed) ----------------",
    "run_simulation <- function(folder) {",
    "  env <- new.env()",
    "  env$print <- function(x, ...) invisible(x)   # simulation.R prints its own plot",
    "  source(file.path(folder, 'simulation.R'), local = env, chdir = TRUE)",
    "  out <- as.data.frame(env$solved_output)",
    "  out[out$evid == 0, , drop = FALSE]           # observations only, as in MVPapp",
    "}",
    "results <- bind_rows(lapply(names(simulations), function(label) {",
    "  out <- run_simulation(simulations[[label]])",
    "  out$simulation <- label",
    "  out",
    "}))",
    "results$simulation <- factor(results$simulation, levels = names(simulations))",
    "results$y <- results[[yvar]]",
    "",
    "## 1. Profiles: median and 95% interval of each simulation --------------------------",
    "profiles <- results %>%",
    "  group_by(simulation, time) %>%",
    "  summarise(median = median(y), lower = quantile(y, 0.025), upper = quantile(y, 0.975), .groups = 'drop')",
    "plot_compare <- ggplot(profiles, aes(x = time / divide_by, y = median, colour = simulation, fill = simulation)) +",
    "  geom_ribbon(aes(ymin = lower, ymax = upper), alpha = 0.2, colour = NA) +",
    "  geom_line(linewidth = 1) +",
    "  labs(x = time_label, y = yvar, colour = NULL, fill = NULL) +",
    "  theme_bw() + theme(legend.position = 'bottom')",
    "if (!is.null(target)) {",
    "  plot_compare <- plot_compare + geom_hline(yintercept = target, linetype = 'longdash', alpha = 0.5)",
    "}",
    "print(plot_compare)",
    "",
    "## 2. Exposures in [start, end] (sampled times only; AUC by the linear trapezoidal rule,",
    "##    Cavg = AUC / time span), per subject, then median and 5th-95th percentiles ----------",
    "exposures <- results %>%",
    "  filter(time >= start, time <= end) %>%",
    "  arrange(simulation, ID, time) %>%",
    "  group_by(simulation, ID) %>%",
    "  summarise(Cmax = max(y), Cmin = min(y),",
    "            AUC  = sum(diff(time) * (head(y, -1) + tail(y, -1)) / 2),",
    "            Cavg = AUC / (max(time) - min(time)), .groups = 'drop')",
    "exposure_summary <- exposures %>%",
    "  group_by(simulation) %>%",
    "  summarise(across(c(Cmax, Cmin, Cavg, AUC),",
    "                   list(median = median, p05 = ~ quantile(.x, 0.05), p95 = ~ quantile(.x, 0.95))),",
    "            n = n(), .groups = 'drop')",
    "print(as.data.frame(exposure_summary))",
    "",
    "## 3. Percentage of subjects above the target at target_at ---------------------------",
    "if (!is.null(target)) {",
    "  above <- results %>%",
    "    filter(round(time, 6) %in% round(target_at, 6)) %>%",
    "    group_by(simulation, time) %>%",
    "    summarise(n_above = sum(y > target), n = n(), percent = round(100 * n_above / n, 1), .groups = 'drop')",
    "  print(as.data.frame(above))",
    "}")
  writeLines(script, file.path(stage, "compare.R"))

  # README.txt: what is in the bundle and how the simulations differ
  readme <- c(
    paste0("MVPapp comparison bundle (MVPapp ", mvp_version(), ", ", format(Sys.Date()), ")"),
    "",
    "Simulations (one folder each, with a standalone model.cpp and simulation.R):",
    paste0("  ", folders, "/  ", names(sims)),
    "",
    describe_differences(sims),
    "",
    "compare.R runs every simulation and redraws the comparison: the profiles (median and 95%",
    paste0("interval) of ", var, ", the exposures (Cmax, Cmin, Cavg, AUC) in the window",
           if (is.null(start) && is.null(end)) " (whole simulation)"
           else paste0(" [", start %||% "start", ", ", end %||% "end", "]"),
           if (!is.null(target)) paste0(", and the percentage of subjects above ", target, " at t = ",
                                        paste(at, collapse = ", ")), "."),
    "Open compare.R and edit the settings at its top to change the comparison.",
    "",
    "Population results match MVPapp to 5 significant digits (MVPapp rounds population output on purpose).")
  writeLines(readme, file.path(stage, "README.txt"))

  # Zip the folder (an existing file is replaced)
  out <- file.path(normalizePath(dirname(file), mustWork = TRUE), basename(file))
  unlink(out)
  zip::zip(out, files = list.files(stage, recursive = TRUE, include.dirs = FALSE), root = stage, mode = "mirror")
  invisible(file)
}
