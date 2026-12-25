# Argument checks shared by the scripting functions

# A single finite number, optionally within [min, max] (or > min with `above`)
check_number <- function(x, name, what = "a single number", min = -Inf, max = Inf, above = FALSE, null_ok = FALSE) {
  if (is.null(x) && null_ok) return(invisible(x))
  ok <- is.numeric(x) && length(x) == 1 && is.finite(x) && (if (above) x > min else x >= min) && x <= max
  if (!ok) stop("`", name, "` must be ", what, ".", call. = FALSE)
  invisible(x)
}

# Stop when columns are missing from a dataset
check_columns <- function(data, cols, arg = "data", hint = "") {
  cols <- unique(cols[!is.null(cols) & nzchar(cols)])
  missing <- setdiff(cols, names(data))
  if (length(missing)) stop("Column(s) not in `", arg, "`: ", paste(missing, collapse = ", "), ".", hint, call. = FALSE)
}

# An optional time window c(start, end)
check_window <- function(window) {
  if (!is.null(window) && (!is.numeric(window) || length(window) != 2 || anyNA(window) || window[1] >= window[2])) {
    stop("`window` must be c(start, end) with start < end (model time units).", call. = FALSE)
  }
  invisible(window)
}

# The path of a file to write
check_file_path <- function(file, what = "the .zip file to write", ext = "zip") {
  if (is.null(file) || !is.character(file) || length(file) != 1 || is.na(file) || !nzchar(file)) {
    stop("`file` must be the path of ", what, ".", call. = FALSE)
  }
  if (!is.null(ext) && !grepl(paste0("\\.", ext, "$"), file, ignore.case = TRUE)) {
    stop("`file` must end in .", ext, " (", what, ").", call. = FALSE)
  }
  folder <- dirname(path.expand(file))
  if (!dir.exists(folder)) {
    stop("The folder ", folder, " does not exist; create it first (dir.create()).", call. = FALSE)
  }
  invisible(file)
}

# The metrics of mvp_exposures(), and the check of a metric's name
exposure_metrics <- c("AUC", "Cmax", "Cmin", "Cavg", "Clast", "Tmax", "Tmin")

check_metric <- function(metric) {
  if (!is.character(metric) || length(metric) != 1 || !metric %in% exposure_metrics) {
    stop("`metric` must be one of ", paste(exposure_metrics, collapse = ", "), ".", call. = FALSE)
  }
}
