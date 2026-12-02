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
#' @param observed,observed_y Optional observed data overlaid on the profile
#'   plot (columns `ID`, `TIME` and `observed_y`).
#' @param observed_cmt,observed_median Only overlay observed rows with these
#'   `CMT` values; add the median of the observed data (see [mvp_plot()]).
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
#'   mvp_compare("50 mg" = low, "100 mg" = high, type = "exposure", metric = "Cmin", start = 144, end = 168)
#' }
#' }
#' @export
mvp_compare <- function(..., var = NULL, type = c("profile", "exposure", "table"), metric = "AUC", start = NULL,
                        end = NULL, interval = c(0.025, 0.975), log_y = FALSE, log_x = FALSE, window = NULL,
                        target = NULL, target_time = NULL, observed = NULL, observed_y = "DV", observed_cmt = NULL,
                        observed_median = FALSE, title = NULL, xlab = NULL, ylab = NULL, show_stats = TRUE) {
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
  if (!is.null(window) && (!is.numeric(window) || length(window) != 2 || window[1] >= window[2])) {
    stop("`window` must be c(start, end) with start < end (model time units).", call. = FALSE)
  }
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
  obs <- observed_for_plot(observed, observed_y, divide_by, observed_cmt)
  check_target_time(target_time)
  p <- ggplot2::ggplot() %>%
    add_observed_layers(obs, "TIMEADJ", observed_y, show_points = !is.null(obs), show_median = isTRUE(observed_median))
  if (!is.null(target_time)) p <- p + ggplot2::geom_vline(xintercept = target_time / divide_by, linetype = "longdash", alpha = 0.5)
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
  if (!is.numeric(target) || length(target) != 1 || !is.finite(target)) stop("`target` must be a single number.", call. = FALSE)
  if (is.null(at) == is.null(metric)) stop("Give either `at` (times) or `metric`.", call. = FALSE)
  rows <- lapply(names(sims), function(nm) {
    s <- sims[[nm]]
    v <- default_output(s, var)
    if (!is.null(metric)) {
      ex <- mvp_exposures(s, v, start = start, end = end)
      if (!metric %in% names(ex)) stop("`metric` must be one of Cmin, Cmax, Cavg, AUC, Clast.", call. = FALSE)
      hit <- if (above) ex[[metric]] > target else ex[[metric]] < target
      return(data.frame(simulation = nm, output = v, metric = metric, window = paste0("[", start %||% min(s$data$TIME), ", ",
                        end %||% max(s$data$TIME), "]"), target = target, n_meeting = sum(hit, na.rm = TRUE),
                        n = nrow(ex), percent = round(100 * mean(hit, na.rm = TRUE), 1), stringsAsFactors = FALSE))
    }
    sampled <- sampled_times(s$data)
    off <- at[!vapply(at, function(t) any(abs(sampled - t) < 1e-8), logical(1))]
    if (length(off)) {
      stop("Time(s) ", paste(off, collapse = ", "), " are not sampling times. Nearest sampled: ",
           paste(vapply(off, function(t) sampled[which.min(abs(sampled - t))], numeric(1)), collapse = ", "), ".", call. = FALSE)
    }
    do.call(rbind, lapply(at, function(t) {
      t_exact <- sampled[which.min(abs(sampled - t))]
      n_all <- length(unique(s$data$ID))
      n_hit <- if (above) {
        pct_above_y_at_x(TRUE, s$data, y_name = v, y_value = target, x_name = "TIME", x_value = t_exact, return_number_ids = TRUE)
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
