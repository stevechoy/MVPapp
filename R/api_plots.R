# Scripting interface: plots and NCA (see R/api.R for the simulations)

#-------------------------------------------------------------------------------
# Plots of simulations
#-------------------------------------------------------------------------------

#' Observed data to overlay on simulation plots
#'
#' Observed data and how to show it, as the app's "Overlay Dataset" options:
#' for [mvp_plot()], [mvp_compare()] and [mvp_open_in_app()].
#'
#' @param data A NONMEM-style data frame (columns `ID`, `TIME` in model time
#'   units, and `y`), or the path of a `.csv` file (read with [mvp_data()]).
#'   `TIME` and `y` are read as numbers (`.` is a missing value).
#' @param y Column to plot.
#' @param cmt Only show rows with these `CMT` values (e.g. the plasma
#'   compartment), as the app's "Filter CMT".
#' @param color Typical subject: colour the data by this column (e.g. `"DOSE"`).
#' @param median Add the median of the data over time.
#' @param median_by Typical subject: one median line per value of this column
#'   (e.g. `"DOSE"`).
#' @param points Show the data as points (default) as well as lines.
#'
#' @returns An `mvp_observed` object. A plain data frame given as `observed`
#'   is used as `mvp_observed(data)`.
#' @examples
#' d <- data.frame(ID = rep(1:2, each = 3), TIME = rep(c(1, 4, 12), 2),
#'                 DV = c(5, 3, 1, 6, 4, 2), CMT = 2, DOSE = c(50, 50, 50, 100, 100, 100))
#' mvp_observed(d, cmt = 2, median = TRUE)
#' @export
mvp_observed <- function(data, y = "DV", cmt = NULL, color = NULL, median = FALSE, median_by = NULL, points = TRUE) {
  if (is.character(data) && length(data) == 1) data <- suppressMessages(mvp_data(data))
  if (!is.data.frame(data)) stop("`data` must be a data frame or the path of a .csv file.", call. = FALSE)
  data <- as.data.frame(data)
  check_columns(data, c("ID", "TIME", y, if (!is.null(cmt)) "CMT", color, median_by),
                hint = " mvp_data() prepares a dataset as the app does (e.g. upper-case names, ID and TIME columns).")
  data <- numeric_columns(data, c("TIME", y))
  text <- c("TIME", y)[!vapply(data[c("TIME", y)], is.numeric, logical(1))]
  if (length(text)) stop("The observed data's ", paste(text, collapse = " and "), " must be numbers.", call. = FALSE)
  if (!is.null(cmt) && !any(data$CMT %in% cmt)) {
    stop("The observed data have no rows with CMT ", paste(cmt, collapse = ", "), ".", call. = FALSE)
  }
  structure(list(data = data, y = y, cmt = cmt, color = color, median = isTRUE(median) || !is.null(median_by),
                 median_by = median_by, points = isTRUE(points)), class = "mvp_observed")
}

#' @export
print.mvp_observed <- function(x, ...) {
  d <- x$data
  cat("<mvp_observed>", x$y, "of", length(unique(d$ID)), "subjects,", nrow(d), "rows",
      if (!is.null(x$cmt)) paste0("(CMT ", paste(x$cmt, collapse = ", "), ")"), "\n")
  shown <- c(if (x$points) "points", if (x$median) paste0("median",
                                                          if (!is.null(x$median_by)) paste(" by", x$median_by)),
             if (!is.null(x$color)) paste("coloured by", x$color))
  cat("  Shown as lines", if (length(shown)) paste0("+ ", paste(shown, collapse = ", ")), "\n")
  invisible(x)
}

# Observed data as an mvp_observed object (a plain data frame gets the default options)
as_observed <- function(observed) {
  if (is.null(observed) || inherits(observed, "mvp_observed")) return(observed)
  mvp_observed(observed)
}

# The rows to plot, with the plot's time axis
observed_for_plot <- function(obs, divide_by) {
  if (is.null(obs)) return(NULL)
  d <- obs$data
  if (!is.null(obs$cmt)) d <- d[d$CMT %in% obs$cmt, , drop = FALSE]
  d$TIMEADJ <- d$TIME / divide_by
  d
}

#' Plot a simulation
#'
#' Draws the app's plot for a result of [mvp_simulate()], [mvp_sensitivity()]
#' or [mvp_batch()]:
#' * typical subject: the simulated profile (Simulation page);
#' * population: median and prediction interval, or individual profiles
#'   (Variability page);
#' * sensitivity: one profile per parameter value (Parameter Sensitivity page);
#' * batch: a tornado or spider plot of an exposure metric.
#'
#' @param x An `mvp_sim` object.
#' @param var Output to plot (default: the model's first captured output).
#' @param log_y,log_x Log scale for the y / x axis.
#' @param title,xlab,ylab Plot title and axis labels (defaults as in the app).
#' @param points Also show the sampling times as points: on the profile
#'   (typical subject, sensitivity) or on the median (population). Useful with
#'   sparse or custom sampling, where the lines between samples are not
#'   simulated.
#' @param observed Optional observed data to overlay: [mvp_observed()], or a
#'   data frame (columns `ID`, `TIME` in model time units, `DV`).
#' @param interval Population: lower and upper quantiles of the prediction
#'   interval (default 2.5th to 97.5th percentile, as in the app).
#' @param individuals Population: show individual profiles instead of the
#'   prediction interval.
#' @param mean Population: add a dashed line for the mean.
#' @param window Time window `c(start, end)` in model time units. Typical
#'   subject and population: the part of the x axis shown (e.g. the last dosing
#'   interval); sensitivity: shaded under each curve; batch: the window of the
#'   exposure metric.
#' @param target Optional value drawn as a dashed horizontal line, e.g. a
#'   target concentration (see [mvp_target()] for the percentage of subjects
#'   above it).
#' @param target_time Optional time (model time units) drawn as a dashed
#'   vertical line, e.g. the time of a target, as the app's "Show
#'   X-intercept".
#' @param type Batch: `"tornado"` or `"spider"`.
#' @param metric Batch: exposure metric, one of `"AUC"`, `"Cmax"`, `"Cmin"`,
#'   `"Cavg"`, `"Clast"`, `"Tmax"`, `"Tmin"`.
#' @param display Batch: show the metric as `"Percentage"` change from the
#'   reference, `"Ratio"` to the reference, or `"Value"`.
#' @param top Batch: show the most sensitive `top` parameters.
#'
#' @returns A ggplot object.
#' @seealso [mvp_simulate()], [mvp_sensitivity()], [mvp_batch()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   sim <- mvp_simulate(mvp_model("1cmt"), dose = mvp_dose(100, ii = 24, n = 5),
#'                       times = mvp_times(120), population = 50)
#'   mvp_plot(sim, "CP", log_y = TRUE)
#' }
#' }
#' @export
mvp_plot <- function(x, var = NULL, log_y = FALSE, log_x = FALSE, title = NULL, xlab = NULL, ylab = NULL,
                     points = FALSE, observed = NULL, interval = c(0.025, 0.975), individuals = FALSE, mean = FALSE,
                     window = NULL, target = NULL, target_time = NULL, type = c("tornado", "spider"), metric = "AUC",
                     display = c("Percentage", "Ratio", "Value"), top = 20) {
  if (!inherits(x, "mvp_sim")) {
    stop("`x` must be a result of mvp_simulate(), mvp_sensitivity() or mvp_batch().", call. = FALSE)
  }
  var  <- default_output(x, var)
  xlab <- xlab %||% x$settings$time_label
  ylab <- ylab %||% var
  ob   <- as_observed(observed)
  obs  <- observed_for_plot(ob, x$settings$divide_by)
  data <- x$data
  check_number(target_time, "target_time", "one time (model time units)", null_ok = TRUE)
  if (!is.null(ob) && x$type != "typical" && (!is.null(ob$color) || !is.null(ob$median_by))) {
    warning("The observed data's `color` and `median_by` are used for typical-subject plots (as in the app); ",
            "ignored here.", call. = FALSE)
  }
  obs_y      <- ob$y %||% "DV"
  obs_points <- isTRUE(ob$points)
  obs_median <- isTRUE(ob$median)

  check_window(window)
  zoom <- function(p) {
    if (!is.null(target) && x$type != "batch") {
      p <- p + ggplot2::geom_hline(yintercept = target, linetype = "longdash", alpha = 0.5)
    }
    if (!is.null(target_time) && x$type != "batch") {
      p <- p + ggplot2::geom_vline(xintercept = target_time / x$settings$divide_by, linetype = "longdash", alpha = 0.5)
    }
    if (is.null(window) || !x$type %in% c("typical", "population")) return(p)
    p + ggplot2::coord_cartesian(xlim = window / x$settings$divide_by)
  }
  zoom(switch(x$type,
    typical = plot_data_with_nm(
      input_dataset1           = data,
      nonmem_dataset           = obs,
      color_data_by            = ob$color,
      xvar                     = "TIMEADJ",
      yvar                     = var,
      log_x_axis               = log_x,
      log_y_axis               = log_y,
      geom_point_sim_option    = points,
      geom_point_data_option   = obs_points,
      stat_summary_data_option = obs_median,
      stat_summary_data_by     = ob$median_by,
      nm_yvar                  = obs_y,
      xlabel                 = xlab,
      ylabel                 = ylab,
      title                  = title,
      line_color_1           = model_1_color),

    population = {
      ok <- is.numeric(interval) && length(interval) == 2 && all(interval >= 0 & interval <= 1) &&
        interval[1] < interval[2]
      if (!isTRUE(ok)) {
        stop("`interval` must be two quantiles between 0 and 1, e.g. c(0.05, 0.95).", call. = FALSE)
      }
      q <- quantile_output(data, yvar = var, lower_quartile = interval[1], upper_quartile = interval[2])
      q$yvar <- q[[var]]
      p <- plot_iiv_data_with_nm(
        input_dataset1         = q,
        nonmem_dataset         = obs,
        line_color_1           = model_1_color,
        xvar                   = "TIMEADJ",
        yvar                   = "yvar",
        log_x_axis             = log_x,
        log_y_axis             = log_y,
        geom_point_data_option = obs_points,
        stat_summary_data_option = obs_median,
        nm_yvar                = obs_y,
        show_ind_profiles      = individuals,
        y_median               = "median_yvar",
        y_mean                 = "mean_yvar",
        show_y_mean            = mean,
        y_min                  = "lower_yvar",
        y_max                  = "upper_yvar",
        title                  = title,
        xlabel                 = xlab,
        ylabel                 = ylab)
      # the app's population plot has no sampling points; mark the median at each sampling time
      if (isTRUE(points)) {
        p <- p + ggplot2::geom_point(data = q, mapping = ggplot2::aes(x = .data$TIMEADJ, y = .data$median_yvar),
                                     inherit.aes = FALSE, color = model_1_color, size = 1.5)
      }
      p
    },

    sensitivity = plot_sensitivity(x, data, var, obs, obs_y, log_x, log_y, points, window, xlab, ylab, title,
                                   obs_points, obs_median),

    batch = plot_batch(x, var, match.arg(type), metric, match.arg(display), window, top, title)
  ))
}

# mvp_plot() for mvp_sensitivity(): the app's min/mid/max plot for up to three values, else one line per value
plot_sensitivity <- function(x, data, var, obs, obs_y, log_x, log_y, points, window, xlab, ylab, title,
                             obs_points = !is.null(obs), obs_median = FALSE) {
  param  <- x$settings$param
  values <- x$settings$values
  divide <- x$settings$divide_by
  x_rng  <- if (is.null(window)) range(data$TIMEADJ) else window / divide
  if (length(values) <= 3) {
    # the app's plot: Min / Mid / Max
    by_value <- lapply(seq_along(values), function(i) data[data$.value == values[i] & data$ID == i, , drop = FALSE])
    pick <- function(i) if (i <= length(values)) by_value[[i]] else NULL
    val  <- function(i) if (i <= length(values)) values[i] else NA
    return(plot_three_data_with_nm(
      input_dataset_min        = pick(1),
      input_dataset_mid        = pick(2),
      input_dataset_max        = pick(3),
      param_name               = param,
      param_min_value          = val(1),
      param_mid_value          = val(2),
      param_max_value          = val(3),
      x_min                    = x_rng[1],
      x_max                    = x_rng[2],
      nonmem_dataset           = obs,
      xvar                     = "TIMEADJ",
      yvar                     = var,
      log_x_axis               = log_x,
      log_y_axis               = log_y,
      geom_point_sim_option    = points,
      geom_point_data_option   = obs_points,
      stat_summary_data_option = obs_median,
      geom_ribbon_option       = !is.null(window),
      geom_vline_option        = !is.null(window),
      nm_yvar                  = obs_y,
      xlabel                   = xlab,
      ylabel                   = ylab,
      title                    = title))
  }
  # more values: one coloured line per value
  data[[param]] <- factor(signif(data$.value, 4), levels = unique(signif(values, 4)))
  p <- ggplot2::ggplot(data, ggplot2::aes(x = .data$TIMEADJ, y = .data[[var]], group = .data$ID,
                                          color = .data[[param]])) %>%
    add_observed_layers(obs, "TIMEADJ", obs_y, show_points = obs_points, show_median = obs_median)
  p <- p + ggplot2::geom_line(alpha = 0.8) + ggplot2::theme_bw() +
    ggplot2::labs(x = xlab, y = ylab) + ggplot2::ggtitle(title)
  if (points) p <- p + ggplot2::geom_point(alpha = 0.7)
  if (!log_x) p <- smart_x_axis(p, xlabel = xlab, max_x = max(data$TIMEADJ))
  add_log_axes(p, logx = log_x, logy = log_y)
}

# mvp_plot() for mvp_batch(): a tornado or spider plot of one exposure metric
plot_batch <- function(x, var, type, metric, display, window, top, title) {
  metrics <- c("AUC", "Cmax", "Cmin", "Cavg", "Clast", "Tmax", "Tmin")
  if (!metric %in% metrics) stop("`metric` must be one of ", paste(metrics, collapse = ", "), ".", call. = FALSE)
  ex <- mvp_exposures(x, var, start = window[1], end = window[2])
  reference_value <- ex[ex$.cat == "Reference", metric][1]
  title <- title %||% ""
  if (type == "tornado") {
    df <- ex[ex$.cat %in% c("Lower", "Upper"), c(".paramname", ".cat", metric)]
    df <- tidyr::pivot_wider(df, names_from = ".cat", values_from = dplyr::all_of(metric), id_cols = ".paramname")
    tornado_plot(df = df, reference_value = reference_value, metric_name = metric, plot_title = title,
                 display_as = display, filter_rows = top, xlabname = "")
  } else {
    df <- ex[ex$.cat != "Reference", c(".paramname", ".ratio", metric)]
    ref_rows <- data.frame(.paramname = unique(df$.paramname), .ratio = 1, stringsAsFactors = FALSE)
    ref_rows[[metric]] <- reference_value
    df <- dplyr::arrange(dplyr::bind_rows(df, ref_rows), .data$.paramname, .data$.ratio)
    spider_plot(df = df, reference_value = reference_value, metric_name = metric, plot_title = title,
                display_as = display, filter_rows = top, ylabname = "")
  }
}

#-------------------------------------------------------------------------------
# Plots of datasets (Data Exploration)
#-------------------------------------------------------------------------------

#' General plot of a dataset
#'
#' The Data Exploration page's general plot: a scatter/line plot of `y`
#' against `x` for all subjects, with optional colouring, facets, median line,
#' regression line, smoother, box plots or quantile bins of `x`.
#'
#' @param data A data frame (e.g. from [mvp_data()]) with an `ID` column, or
#'   the path of a `.csv` (or tab-delimited `.txt`) file.
#'   Dosing rows (`EVID >= 1`) are left out.
#' @param x,y Column names for the axes.
#' @param color Optional column to colour by.
#' @param facet Optional column(s) to facet by.
#' @param median_line Add a median line over binned `x`; `median_by` splits it by a column.
#' @param median_by Optional column to split the median line by.
#' @param boxplot Box plots of `y` per `x` value (one row per subject).
#' @param quantize Number of quantile bins for a continuous `x` (0 = off); shown as box plots.
#' @param lm Add a linear regression line and its equation.
#' @param smoother Add a smoother.
#' @param log_x,log_y Log scale for the axes.
#' @param cmt Optional compartment(s) to keep (`CMT` column).
#' @param title Optional plot title.
#' @param label_size Size of count and equation labels (0 hides them).
#'
#' @returns A ggplot object.
#' @seealso [mvp_ind_plot()]
#' @examples
#' d <- data.frame(ID = rep(1:3, each = 4), TIME = rep(c(0, 1, 2, 4), 3),
#'                 DV = c(0, 5, 4, 2, 0, 6, 5, 3, 0, 4, 3, 1), DOSE = rep(c(10, 20, 30), each = 4))
#' mvp_data_plot(d, x = "TIME", y = "DV", color = "DOSE")
#' @export
mvp_data_plot <- function(data, x, y, color = NULL, facet = NULL, median_line = FALSE, median_by = NULL,
                          boxplot = FALSE, quantize = 0, lm = FALSE, smoother = FALSE, log_x = FALSE, log_y = FALSE,
                          cmt = NULL, title = NULL, label_size = 3) {
  data <- read_dataset(data)
  check_columns(data, c("ID", x, y, color, facet, median_by, if (!is.null(cmt)) "CMT"))
  data <- numeric_columns(data)
  do_data_page_plot(nmd = data, filter_cmt = if (is.null(cmt)) "NULL" else cmt, x_axis = x, y_axis = y,
                    color_by = color %||% "", med_line = median_line, med_line_by = median_by %||% "",
                    boxplot = boxplot, num_quantiles = quantize, dolm = lm, smoother = smoother,
                    facet_name = facet, logy = log_y, logx = log_x, plot_title = title, label_size = label_size)
}

#' Individual plots of a dataset
#'
#' The Data Exploration page's individual plots: one panel per subject, with
#' optional dose bars, LLOQ line, sorting and highlighting. Draws one page, or
#' writes all pages to a PDF file.
#'
#' @inheritParams mvp_data_plot
#' @param page Page to draw.
#' @param nrow,ncol Panels per page (rows and columns).
#' @param ids Optional subject IDs to show (instead of a page).
#' @param sort_by Optional column(s) to sort and label the panels by.
#' @param dose Optional dose column for dose bars (needs `EVID` in the data).
#' @param dose_units Text after the dose labels, e.g. `" mg"`.
#' @param lloq Optional LLOQ column, drawn as a dashed line.
#' @param same_scale Use the same axes on every panel.
#' @param highlight,highlight_values Optional column, and its values, whose
#'   records are highlighted.
#' @param file Optional path of a PDF file: all pages are written to it, as the
#'   app's "Download All Pages"; nothing is written by default.
#' @param width,height Page size of the PDF, in inches.
#'
#' @returns A ggplot object (the page), or, with `file`, invisibly the path.
#' @seealso [mvp_data_plot()]
#' @examples
#' d <- data.frame(ID = rep(1:3, each = 4), TIME = rep(c(0, 1, 2, 4), 3),
#'                 DV = c(0, 5, 4, 2, 0, 6, 5, 3, 0, 4, 3, 1))
#' mvp_ind_plot(d, x = "TIME", y = "DV", nrow = 1, ncol = 3)
#' @export
mvp_ind_plot <- function(data, x, y, page = 1, nrow = 4, ncol = 4, ids = NULL, sort_by = NULL, color = NULL,
                         dose = NULL, dose_units = "", lloq = NULL, same_scale = FALSE, highlight = NULL,
                         highlight_values = NULL, lm = FALSE, log_x = FALSE, log_y = FALSE, cmt = NULL,
                         title = NULL, label_size = 3, file = NULL, width = 16, height = 9) {
  data <- read_dataset(data)
  check_columns(data, c("ID", x, y, color, sort_by, dose, lloq, highlight, if (!is.null(cmt)) "CMT"))
  data <- numeric_columns(data)
  trimmed <- trim_columns(data = data, x_axis = x, y_axis = y, color = color %||% "", sort_by = sort_by,
                          type_of_plot = "ind_plot", ind_dose_colname = dose %||% "",
                          highlight_var = highlight %||% "", lloq_colname = lloq %||% "")
  draw_page <- function(p, id_filter) {
    do_data_page_ind_plot(nmd = trimmed, rownums = nrow, colnums = ncol, pagenum = p, filter_id = id_filter,
                          filter_cmt = if (is.null(cmt)) "NULL" else cmt, sort_by = sort_by, strat_by = "",
                          highlight_range = "80%", x_axis = x, y_axis = y, color_by = color %||% "",
                          boxplot = FALSE, dolm = lm, logy = log_y, logx = log_x, plot_title = title,
                          label_size = label_size, highlight_var = highlight %||% "",
                          highlight_var_values = highlight_values, plot_dosing = !is.null(dose),
                          dose_col = dose %||% "", dose_units = dose_units, lloq_name = lloq %||% "",
                          same_scale = same_scale)
  }
  if (is.null(file)) {
    n_pages <- ceiling(length(unique(data$ID)) / (nrow * ncol))
    if (is.null(ids) && (page < 1 || page > n_pages)) stop("`page` must be between 1 and ", n_pages, ".", call. = FALSE)
    return(draw_page(page, if (is.null(ids)) "" else ids))
  }
  n_pages <- if (is.null(ids)) ceiling(length(unique(data$ID)) / (nrow * ncol)) else 1
  pages <- lapply(seq_len(n_pages), function(p) draw_page(p, if (is.null(ids)) "" else ids))
  old_device <- grDevices::dev.cur()
  grDevices::pdf(file = file, width = width, height = height)
  on.exit({
    grDevices::dev.off()
    if (old_device > 1) grDevices::dev.set(old_device)
  }, add = TRUE)
  print_ind_pages(pages, rownums = nrow)
  invisible(file)
}

#-------------------------------------------------------------------------------
# NCA
#-------------------------------------------------------------------------------

#' Non-compartmental analysis of a dataset
#'
#' The Data Exploration page's NCA (via the 'NonCompart' and 'ncar'
#' packages, which need to be installed): one row of NCA parameters per
#' subject (and group), optionally with the PDF report.
#'
#' @param data A data frame with one row per record, or the path of a `.csv`
#'   (or tab-delimited `.txt`) file. Dosing rows (`EVID >= 1`)
#'   are only used to find the doses. When there are several compartments,
#'   the most frequent one is used, as in the app.
#' @param subject,time,conc Column names of the subject, time and
#'   concentration.
#' @param dose Column with the dose (taken from each subject's first positive
#'   dosing record, or from the observation rows), or a single number for all
#'   subjects.
#' @param keys Optional extra grouping column (e.g. a period or dose group).
#' @param route `"Extravascular"`, `"Bolus"` or `"Infusion"`.
#' @param dur Infusion duration.
#' @param down AUC method: `"Linear"` or `"Log"` (linear-up log-down).
#' @param dose_unit,time_unit,conc_unit Units, used for the units of the results.
#' @param mw Molecular weight, needed for clearance and volume when the dose
#'   and concentration units differ in mass/mole (0 = not used).
#' @param report Optional path of a PDF report to write (nothing is written by
#'   default).
#'
#' @returns A data frame of NCA parameters (columns as in `NonCompart::tblNCA()`).
#' @examples
#' \donttest{
#' if (requireNamespace("NonCompart", quietly = TRUE) && requireNamespace("ncar", quietly = TRUE)) {
#'   d <- data.frame(ID = rep(1:2, each = 6), TIME = rep(c(0.5, 1, 2, 4, 8, 12), 2),
#'                   DV = c(4, 6, 5, 3, 1.5, 0.7, 5, 7, 6, 3.5, 1.6, 0.8), AMT = 100)
#'   mvp_nca(d, dose = "AMT")
#' }
#' }
#' @export
mvp_nca <- function(data, subject = "ID", time = "TIME", conc = "DV", dose = "AMT", keys = NULL,
                    route = c("Extravascular", "Bolus", "Infusion"), dur = 0, down = c("Linear", "Log"),
                    dose_unit = "mg", time_unit = "h", conc_unit = "ug/L", mw = 0, report = NULL) {
  rlang::check_installed(c("ncar", "NonCompart"), reason = "for NCA.")
  route <- match.arg(route)
  down  <- match.arg(down)
  all_data <- read_dataset(data)
  dose_is_col <- is.character(dose) && length(dose) == 1
  check_columns(all_data, c(subject, time, conc, keys, if (dose_is_col) dose))
  all_data <- numeric_columns(all_data, c(time, conc, if (dose_is_col) dose))
  obs <- all_data
  if ("EVID" %in% names(obs)) obs <- obs[obs$EVID == 0, , drop = FALSE]
  if ("CMT" %in% names(obs) && length(unique(obs$CMT)) > 1) {
    counts <- table(obs$CMT)
    keep   <- names(counts)[counts == max(counts)][1]
    message("Several compartments: using the most frequent one (CMT = ", keep, ") for the NCA.")
    obs <- obs[as.character(obs$CMT) == keep, , drop = FALSE]
  }
  obs <- obs[do.call(order, unname(as.list(obs[c(keys, subject, time)]))), , drop = FALSE]
  doses <- if (dose_is_col) {
    nca_dose_vector(obs, all_data, subject, keys, dose)
  } else {
    if (!is.numeric(dose) || length(dose) != 1) stop("`dose` must be a column name or a single number.", call. = FALSE)
    dose
  }
  key <- c(subject, keys)
  res <- tblNCA_progress(obs, key = key, colTime = time, colConc = conc, dose = doses, adm = route, dur = dur,
                         doseUnit = dose_unit, timeUnit = time_unit, concUnit = conc_unit, down = down,
                         MW = mw, show_progress = FALSE)
  res <- res[, vapply(res, function(v) any(!is.na(v)), logical(1)), drop = FALSE]
  if (!is.null(report)) {
    pdfNCA_wm(fileName = report, concData = obs, key = key, colTime = time, colConc = conc, dose = doses,
              adm = route, dur = dur, doseUnit = dose_unit, timeUnit = time_unit, concUnit = conc_unit,
              down = down, MW = mw, watermark = FALSE, show_progress = FALSE)
  }
  as.data.frame(res)
}
