# Scripting interface: MVPapp's simulations, sensitivity analyses, NCA and plots
# from R code, without the Shiny app. Every function calls the same internal
# helpers as the app, so the numbers and plots match the app.

#-------------------------------------------------------------------------------
# Templates
#-------------------------------------------------------------------------------

# id -> name of the built-in model templates (names as in the app's model list)
mvp_template_ids <- c(
  "1cmt"                 = "1 Compartment PK",
  "1cmt_lag"             = "1 Compartment PK with Lag time",
  "1cmt_abs"             = "1 Compartment PK with Absorption Compartment",
  "1cmt_transit"         = "1 Compartment PK (Transit Absorption)",
  "2cmt"                 = "2 Compartment PK",
  "2cmt_abs"             = "2 Compartment PK with Absorption Compartment",
  "2cmt_mm"              = "2 Compartment PK (Michaelis-Menten)",
  "2cmt_tmdd"            = "2 Compartment PK (Target Mediated Drug Disposition)",
  "2cmt_qe_tmdd"         = "2 Compartment PK (Quasi Equilibrium TMDD)",
  "2cmt_mm_tmdd"         = "2 Compartment PK (Michaelis-Menten TMDD)",
  "pkpd_indirect"        = "2 Compartment PK/PD (Indirect Effect)",
  "pk_tgi"               = "PK Tumor Growth Inhibition Model",
  "kpd_tgi"              = "KPD Tumor Growth Inhibition Model",
  "tte_gompertz"         = "Time To Event Model (Gompertz)",
  "tte_weibull"          = "Time To Event Model (Weibull)",
  "tte_loglogistic"      = "Time To Event Model (Log-logistic)",
  "pkpd_adaptive_dose"   = "PKPD with Adaptive Dosing Regimen",
  "pk_adaptive_interval" = "PK with Adaptive Dosing Interval",
  "pk_parallel_abs"      = "PK with Parallel Zero and First-order Absorption",
  "pk_sequential_abs"    = "PK with Sequential Zero and First-order Absorption",
  "blank"                = "Blank Template"
)

# mrgsolve code of a template (the string assigned to `model_code` in the app's editor)
template_model_code <- function(id) {
  env <- new.env(parent = baseenv())
  eval(parse(text = model_switch_conditions(mvp_template_ids[[id]], "")), envir = env)
  env$model_code
}

# A template id (or the app's name of a template) as an id of mvp_template_ids
resolve_template <- function(template) {
  if (!is.character(template) || length(template) != 1 || is.na(template)) {
    stop("`template` must be a single template id, see mvp_templates().", call. = FALSE)
  }
  key <- tolower(trimws(template))
  if (key %in% names(mvp_template_ids)) return(key)
  by_name <- names(mvp_template_ids)[tolower(mvp_template_ids) == key]
  if (length(by_name) == 1) return(by_name)
  stop("Unknown template '", template, "'. Available ids: ",
       paste(names(mvp_template_ids), collapse = ", "), " (see mvp_templates()).", call. = FALSE)
}

#' Built-in model templates
#'
#' The model templates of the app's "Select Model" list, by id. Pass an id to
#' [mvp_model()].
#'
#' @returns A data frame with columns `id`, `name` (as in the app) and
#'   `description` (the template's `$PROB` line).
#' @seealso [mvp_model()], [mvp_params()]
#' @examples
#' mvp_templates()
#' @export
mvp_templates <- function() {
  descr <- vapply(names(mvp_template_ids), function(id) {
    code  <- template_model_code(id)
    lines <- trimws(strsplit(code, "\n", fixed = TRUE)[[1]])
    i     <- which(toupper(lines) %in% c("$PROB", "$PROBLEM"))
    if (length(i) == 0 || i[1] == length(lines)) return("")
    sub("^-\\s*", "", lines[i[1] + 1])
  }, character(1))
  data.frame(id = names(mvp_template_ids), name = unname(mvp_template_ids),
             description = unname(descr), stringsAsFactors = FALSE)
}

#-------------------------------------------------------------------------------
# Models
#-------------------------------------------------------------------------------

#' Compile a model
#'
#' Compiles one of the built-in templates, your own mrgsolve code, or a model
#' file, as the app's "Generate Model" button does.
#'
#' @param template A template id or name from [mvp_templates()], e.g. `"2cmt"`.
#' @param code mrgsolve model code (a single string).
#' @param file Path to a model file: an mrgsolve `.cpp` (or `.mod`/text) file,
#'   code saved from the app's editor, or a NONMEM control stream. A NONMEM
#'   model is translated with 'nonmem2mrgsolve' when its `.ext` file is next to
#'   it (or given as `ext_file`) and the package is installed; otherwise use
#'   [mvp_translate()] (AI translation).
#' @param ext_file For a NONMEM `file`: its `.ext` file, if not next to it.
#' @param params Optional named list of parameter values, e.g.
#'   `list(CL = 3, VC = 10)`. Names must be parameters of the model (see
#'   [mvp_params()]).
#' @param quiet If `FALSE`, show mrgsolve's build messages.
#'
#' @details Give exactly one of `template`, `code` or `file`. Compiling needs a
#'   C++ compiler (Rtools on Windows) and takes a few seconds. Each compiled
#'   model gets a unique name, so several models can be used side by side; a
#'   template is compiled once per R session and then reused. If
#'   the code does not compile, the error message holds the compiler's errors
#'   (also in the condition's `details`, class `mvp_compile_error`).
#'
#' @returns An mrgsolve model object (`mrgmod`), which can also be used with
#'   mrgsolve directly.
#' @seealso [mvp_templates()], [mvp_params()], [mvp_simulate()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   mod <- mvp_model("2cmt", params = list(CL = 3, VC = 10))
#'   mvp_params(mod)
#' }
#' }
#' @export
mvp_model <- function(template = NULL, code = NULL, file = NULL, params = NULL, ext_file = NULL, quiet = TRUE) {
  n_sources <- sum(!is.null(template), !is.null(code), !is.null(file))
  if (n_sources != 1) stop("Give exactly one of `template`, `code` or `file`.", call. = FALSE)
  if (!is.null(template)) {
    # templates are compiled once per R session (each compile loads another shared library)
    label <- resolve_template(template)
    mod <- template_cache[[label]]
    if (is.null(mod) || !mrgsolve::is.mrgmod(mod)) {
      mod <- compile_model_code(paste0("mvp-", gsub("[^A-Za-z0-9]", "", label), "-", new_model_suffix()),
                                template_model_code(label), quiet = quiet)
      assign(label, mod, envir = template_cache)
    }
    return(set_model_params(mod, params))
  } else if (!is.null(file)) {
    m     <- read_model_file(file)
    label <- tools::file_path_sans_ext(basename(file))
    if (m$kind == "nonmem") {
      ext <- if (isTRUE(m$embedded)) NULL else find_ext_file(file, ext_file)
      if (is.null(ext) || !has_nonmem2mrgsolve()) {
        stop(basename(file), " is a NONMEM model. To translate it to mrgsolve, either give its .ext file ",
             "(next to it or as `ext_file`) with the 'nonmem2mrgsolve' package installed",
             if (is.null(ext)) "" else " (not installed)", ", or use mvp_translate() (AI translation).", call. = FALSE)
      }
      if (!quiet) {
        message("Translating ", basename(file), " with nonmem2mrgsolve (final estimates from ", basename(ext), ").")
      }
      code <- translate_nonmem(file, ext)
    } else if (m$kind == "document") {
      stop(basename(file), " does not look like mrgsolve or NONMEM code. To translate a model description ",
           "(e.g. a paper), use mvp_translate().", call. = FALSE)
    } else {
      code <- m$code
    }
  } else {
    if (!is.character(code) || length(code) < 1) stop("`code` must be mrgsolve model code (a string).", call. = FALSE)
    label <- "custom"
    code  <- paste(code, collapse = "\n")
  }
  name <- paste0("mvp-", gsub("[^A-Za-z0-9]", "", label), "-", new_model_suffix())
  set_model_params(compile_model_code(name, code, quiet = quiet), params)
}

template_cache <- new.env(parent = emptyenv())


# A loaded model, or a template id loaded as one
as_mvp_model <- function(model) {
  if (mrgsolve::is.mrgmod(model)) return(model)
  if (is.character(model) && length(model) == 1) return(mvp_model(template = model))
  stop("`model` must be a model from mvp_model() (or an mrgsolve model), or a template id.", call. = FALSE)
}

# Set named parameter values on a model; unknown names are an error
set_model_params <- function(mod, params) {
  if (is.null(params) || length(params) == 0) return(mod)
  params <- as.list(params)
  if (is.null(names(params)) || any(!nzchar(names(params)))) {
    stop("`params` must be named, e.g. list(CL = 3).", call. = FALSE)
  }
  known   <- names(mrgsolve::param(mod))
  unknown <- setdiff(names(params), known)
  if (length(unknown) > 0) {
    stop("Unknown parameter(s): ", paste(unknown, collapse = ", "), ". The model's parameters are: ",
         paste(known, collapse = ", "), ".", call. = FALSE)
  }
  bad <- !vapply(params, function(v) is.numeric(v) && length(v) == 1 && is.finite(v), logical(1))
  if (any(bad)) {
    stop("Parameter values must be single finite numbers: ", paste(names(params)[bad], collapse = ", "), call. = FALSE)
  }
  mrgsolve::param(mod, params)
}

# OMEGA/SIGMA: named diagonal values (e.g. c(ECL = 0.1)) or a full matrix
set_model_matrix <- function(mod, values, name_of_matrix) {
  if (is.null(values)) return(mod)
  arg <- if (name_of_matrix == "omega") "omega" else "sigma"
  if (is.matrix(values)) {
    return(if (arg == "omega") mrgsolve::omat(mod, values) else mrgsolve::smat(mod, values))
  }
  if (!is.numeric(values) || is.null(names(values))) {
    stop("`", arg, "` must be a matrix or named variances, e.g. c(ECL = 0.1).", call. = FALSE)
  }
  tab <- extract_matrix(mod, name_of_matrix = name_of_matrix)
  unknown <- setdiff(names(values), colnames(tab))
  if (length(unknown) > 0) {
    stop("Unknown ", toupper(arg), " name(s): ", paste(unknown, collapse = ", "), ". The model's names are: ",
         paste(colnames(tab), collapse = ", "), ".", call. = FALSE)
  }
  for (nm in names(values)) {
    j <- match(nm, colnames(tab))
    tab[j, j] <- as.character(values[[nm]])
  }
  updated <- reconstruct_matrices(mod, tab, name_of_matrix = name_of_matrix)
  if (!isTRUE(check_matrix(input_model_object = mod, input_matrix = updated))) {
    stop("The ", toupper(arg), " values are not valid (see the messages above).", call. = FALSE)
  }
  update_variability(mod, updated, name_of_matrix = name_of_matrix, check_validity = FALSE)
}

# An OMEGA/SIGMA block as a plain matrix, named by its labels where it has them
matrix_with_labels <- function(m) {
  mat <- as.matrix(m)
  labs <- unlist(labels(m))
  if (length(labs) == nrow(mat) && !all(labs == "...")) dimnames(mat) <- list(labs, labs)
  mat
}

#' Parameters, outputs and variability of a model
#'
#' What an [mvp_model()] contains: parameter names, values and descriptions,
#' compartments, captured outputs, and the OMEGA and SIGMA matrices.
#'
#' @param model A model from [mvp_model()] (or an mrgsolve model).
#'
#' @returns A list with `parameters` (data frame: `name`, `value`,
#'   `description`, `unit`), `compartments` (data frame: `number`, `name`,
#'   `description`), `outputs` (names that can be plotted: captured variables
#'   and compartments), `omega` and `sigma` (matrices, labelled when the model
#'   labels them).
#' @seealso [mvp_model()]
#' @examples
#' \donttest{
#' if (interactive()) mvp_params(mvp_model("1cmt"))
#' }
#' @export
mvp_params <- function(model) {
  mod     <- as_mvp_model(model)
  details <- tryCatch(as.data.frame(mrgsolve::as.list(mod)$details$data), error = function(e) NULL)
  describe <- function(block, names, field) {
    if (is.null(details) || !field %in% names(details)) return(rep("", length(names)))
    d <- details[details$block == block, , drop = FALSE]
    out <- d[[field]][match(names, d$name)]
    out[is.na(out) | out == "."] <- ""
    out
  }
  p    <- unlist(as.list(mrgsolve::param(mod)))
  cmts <- mrgsolve::outvars(mod)$cmt
  structure(list(
    parameters   = data.frame(name = names(p), value = unname(p),
                              description = describe("PARAM", names(p), "descr"),
                              unit = describe("PARAM", names(p), "unit"), stringsAsFactors = FALSE),
    compartments = data.frame(number = seq_along(cmts), name = cmts,
                              description = describe("CMT", cmts, "descr"), stringsAsFactors = FALSE),
    outputs      = c(mrgsolve::outvars(mod)$capture, cmts),
    omega        = matrix_with_labels(mrgsolve::omat(mod)),
    sigma        = matrix_with_labels(mrgsolve::smat(mod))
  ), class = "mvp_params")
}

#' @export
print.mvp_params <- function(x, ...) {
  cat("Parameters:\n"); print(x$parameters, row.names = FALSE)
  cat("\nCompartments:\n"); print(x$compartments, row.names = FALSE)
  cat("\nOutputs:", paste(x$outputs, collapse = ", "), "\n")
  cat("\nOMEGA:\n"); print(x$omega)
  cat("\nSIGMA:\n"); print(x$sigma)
  invisible(x)
}

#-------------------------------------------------------------------------------
# Dosing, sampling and populations
#-------------------------------------------------------------------------------

#' A dosing regimen
#'
#' One dosing regimen, as a row of the app's dosing table. Combine several with
#' `c()`, e.g. a loading dose followed by maintenance doses.
#'
#' @param amt Dose amount, in the model's amount units.
#' @param ii Dosing interval (time between doses). Needed when `n > 1`.
#' @param n Total number of doses.
#' @param start Time of the first dose.
#' @param cmt Dosing compartment: a name or number. `NULL` (default) uses the
#'   model's first compartment (the depot for models with an absorption
#'   compartment, the central compartment otherwise).
#' @param tinf Infusion duration; 0 for a bolus or oral dose.
#'
#' @returns A data frame of class `mvp_dose`, one row per regimen.
#' @seealso [mvp_simulate()]
#' @examples
#' # 100 mg loading dose, then 50 mg once weekly for 12 weeks (time in hours)
#' c(mvp_dose(100), mvp_dose(50, ii = 168, n = 12, start = 168))
#' @export
mvp_dose <- function(amt, ii = 0, n = 1, start = 0, cmt = NULL, tinf = 0) {
  for (nm in c("amt", "ii", "start", "tinf")) check_number(get(nm), nm, "a single non-negative number", min = 0)
  check_number(n, "n", "a single positive number", min = 0, above = TRUE)
  if (n != round(n)) stop("`n` must be a whole number of doses.", call. = FALSE)
  if (n > 1 && ii <= 0) stop("`ii` (the dosing interval) must be > 0 when `n` > 1.", call. = FALSE)
  if (!is.null(cmt) && (length(cmt) != 1 || is.na(cmt))) {
    stop("`cmt` must be a single compartment name or number.", call. = FALSE)
  }
  out <- data.frame(amt = amt, ii = ii, n = n, start = start,
                    cmt = if (is.null(cmt)) NA_character_ else as.character(cmt),
                    tinf = tinf, stringsAsFactors = FALSE)
  class(out) <- c("mvp_dose", "data.frame")
  out
}

#' @export
c.mvp_dose <- function(...) {
  out <- do.call(rbind, lapply(list(...), as.data.frame))
  rownames(out) <- NULL
  class(out) <- c("mvp_dose", "data.frame")
  out
}

# Dosing as an mrgsolve event object, built as in the app (generate_dosing_regimens())
as_mvp_events <- function(dose, mod, pred_model = FALSE, mw_conversion = 1) {
  cmts <- mrgsolve::outvars(mod)$cmt
  if (is.null(dose)) dose <- mvp_dose(0)
  if (inherits(dose, "ev")) {
    if (mw_conversion != 1) {
      d <- as.data.frame(dose)
      d$amt <- d$amt * mw_conversion
      if ("rate" %in% names(d)) d$rate[d$rate > 0] <- d$rate[d$rate > 0] * mw_conversion
      dose <- mrgsolve::as.ev(d)
    }
    return(dose)
  }
  if (!is.data.frame(dose) || !all(c("amt") %in% names(dose))) {
    stop("`dose` must come from mvp_dose() (or be an mrgsolve event object).", call. = FALSE)
  }
  dose <- as.data.frame(dose)
  for (col in c("ii", "n", "start", "tinf")) if (!col %in% names(dose)) dose[[col]] <- switch(col, n = 1, 0)
  if (!"cmt" %in% names(dose)) dose$cmt <- NA_character_
  regimens <- lapply(seq_len(nrow(dose)), function(i) {
    cmt <- dose$cmt[i]
    if (pred_model) {
      cmt <- 0
    } else if (is.na(cmt) || cmt == "") {
      if (length(cmts) == 0) stop("The model has no compartments to dose into.", call. = FALSE)
      cmt <- cmts[1]
    } else if (grepl("^[0-9]+$", cmt)) {
      k <- as.integer(cmt)
      if (k < 1 || k > length(cmts)) stop("Compartment ", cmt, " does not exist. The model's compartments are: ",
                                          paste(cmts, collapse = ", "), ".", call. = FALSE)
      cmt <- cmts[k]
    } else if (!cmt %in% cmts) {
      stop("Unknown compartment '", cmt, "'. The model's compartments are: ", paste(cmts, collapse = ", "), ".",
           call. = FALSE)
    }
    list(amt = dose$amt[i], delay_time = dose$start[i], cmt = cmt, tinf = dose$tinf[i],
         total = dose$n[i], ii = dose$ii[i])
  })
  generate_dosing_regimens(regimens, mw_conversion = mw_conversion, create_dummy_ev = TRUE)
}

# The app's "Transform Dose" by molecular weight: dose / MW * factor
mw_conversion_factor <- function(mw, mw_factor) if (is.null(mw)) 1 else mw_factor / mw

#' Dosing options
#'
#' Options that apply to all doses of a simulation, as on the app's Simulation
#' page ("Transform Dose" and the infusion settings), for [mvp_simulate()],
#' [mvp_sensitivity()] and [mvp_batch()].
#'
#' @param weight_based If `TRUE`, doses are per kg: each dose is multiplied by
#'   the subject's weight (`wt_name`): the population's covariate if there is
#'   one, else the model's parameter. Without either, the simulation stops with
#'   an error.
#' @param wt_name Name of the weight covariate or parameter.
#' @param mw Molecular weight (g/mol) to convert doses: each dose is divided
#'   by `mw` and multiplied by `mw_factor`. `NULL` (default): doses are used as
#'   given.
#' @param mw_factor Multiplication factor for `mw`. The default, `1e6`,
#'   converts mg to nmol (and mg/kg to nmol/kg).
#' @param model_duration,model_rate Infusion duration (`D_`) or rate (`R_`)
#'   set in the model code. `NULL` (default) turns them on when the model code
#'   sets them, as the app does.
#'
#' @returns An `mvp_dose_options` object.
#' @examples
#' mvp_dose_options(weight_based = TRUE)    # doses in mg/kg
#' mvp_dose_options(mw = 150000)            # doses in mg, model amounts in nmol
#' @export
mvp_dose_options <- function(weight_based = FALSE, wt_name = "WT", mw = NULL, mw_factor = 1e6,
                             model_duration = NULL, model_rate = NULL) {
  if (!is.logical(weight_based) || length(weight_based) != 1 || is.na(weight_based)) {
    stop("`weight_based` must be TRUE or FALSE.", call. = FALSE)
  }
  if (!is.character(wt_name) || length(wt_name) != 1) {
    stop("`wt_name` must be a parameter or covariate name.", call. = FALSE)
  }
  check_number(mw, "mw", "a positive molecular weight (g/mol)", min = 0, above = TRUE, null_ok = TRUE)
  check_number(mw_factor, "mw_factor", "a positive number", min = 0, above = TRUE)
  for (nm in c("model_duration", "model_rate")) {
    v <- get(nm)
    if (!is.null(v) && (!is.logical(v) || length(v) != 1 || is.na(v))) {
      stop("`", nm, "` must be NULL (automatic), TRUE or FALSE.", call. = FALSE)
    }
  }
  structure(list(weight_based = weight_based, wt_name = wt_name, mw = mw, mw_factor = mw_factor,
                 model_duration = model_duration, model_rate = model_rate), class = "mvp_dose_options")
}

#' @export
print.mvp_dose_options <- function(x, ...) {
  cat("<mvp_dose_options> ", if (x$weight_based) paste0("doses per kg (", x$wt_name, ")") else "doses as given",
      if (!is.null(x$mw)) paste0("; divided by MW ", x$mw, " and multiplied by ", x$mw_factor),
      if (!is.null(x$model_duration)) paste0("; duration modelled: ", x$model_duration),
      if (!is.null(x$model_rate)) paste0("; rate modelled: ", x$model_rate), "\n", sep = "")
  invisible(x)
}

# mvp_dose_options() defaults, or the user's (checked) dose options
as_dose_options <- function(x) {
  if (is.null(x)) return(mvp_dose_options())
  if (!inherits(x, "mvp_dose_options")) stop("`dose_options` must come from mvp_dose_options().", call. = FALSE)
  x
}

#' Sampling times
#'
#' Times at which the model output is recorded, as the app's "Max Sampling
#' Time" and "Sampling Frequency" options, or given explicitly.
#'
#' @param end Last sampling time (model time units, usually hours).
#' @param every Time between samples.
#' @param times Explicit sampling times (used instead of `end` and `every`).
#' @param add_zero Also sample at time 0 (as the app's "Add Sampling at Time 0").
#'
#' @returns A sorted numeric vector of sampling times.
#' @seealso [mvp_simulate()]
#' @examples
#' mvp_times(end = 24, every = 4)
#' # hourly for 13 weeks
#' length(mvp_times(end = 13 * 168, every = 1))
#' @export
mvp_times <- function(end = 24, every = 1, times = NULL, add_zero = TRUE) {
  if (!is.null(times)) {
    if (!is.numeric(times) || any(!is.finite(times)) || any(times < 0)) {
      stop("`times` must be non-negative numbers.", call. = FALSE)
    }
    out <- times
  } else {
    check_number(end, "end", "a positive number", min = 0, above = TRUE)
    check_number(every, "every", "a positive number no larger than `end`", min = 0, max = end, above = TRUE)
    out <- seq(from = every, to = end, by = every)
  }
  if (add_zero) out <- c(0, out)
  sort(unique(out))
}

#' A virtual population
#'
#' Samples subjects from one of the app's virtual patient databases (NHANES,
#' CDC or WHO growth data), or makes `n` subjects without covariates
#' (`db = "None"`), as on the app's Variability page.
#'
#' @param n Number of subjects.
#' @param db `"None"`, `"NHANES"`, `"CDC"` or `"WHO"`. See [nhanes.filtered],
#'   [cdc.expand] and [who.expand].
#' @param age Age range in years, `c(lower, upper)`. Bounds are inclusive and
#'   compared in months (`age * 12`), as in the app. Defaults: 18 to 65 years for
#'   NHANES (as in the app), the whole database for CDC and WHO.
#' @param wt Weight range in kg.
#' @param bmi Body mass index range in kg/m^2.
#' @param prop_male Proportion of males (`SEX = 0`), between 0 and 1.
#' @param seed Random seed for the sampling. The random number state of the R
#'   session is left unchanged.
#' @param covariates Extra covariates drawn from distributions, as the app's
#'   "Covariate Distributions" tab: a named list of [mvp_covariate()], e.g.
#'   `list(CRCL = mvp_covariate("normal", mean = 110, sd = 20))`. Names that
#'   mrgsolve reads as dosing or time (`TIME`, `AMT`, `RATE`, `CMT`, `EVID`,
#'   `II`, `ADDL`, `SS`, `TINF`) are not allowed.
#' @param data,data_columns Covariates sampled from a dataset's subjects, as
#'   the app's "Use dataset covariate distributions": a data frame with an `ID`
#'   column (one value per subject is used) and the columns to take. Sampled
#'   without replacement when the dataset has exactly `n` subjects, otherwise
#'   with replacement. They replace database columns of the same name.
#'
#' @returns A data frame with one row per subject: `ID` (1 to `n`) and, from a
#'   database, `SEX`, `AGEMO`, `AGE` (years), `WT` (kg), `HT` (cm), `BMI` and
#'   `BSA` (m^2), plus any extra covariates. Columns named as model parameters
#'   replace those parameters in [mvp_simulate()] (e.g. `WT`, `CRCL`).
#' @seealso [mvp_simulate()]
#' @examples
#' pop <- mvp_population(100, db = "NHANES", age = c(6, 12), seed = 1)
#' summary(pop$WT)
#' @export
mvp_population <- function(n = 20, db = c("None", "NHANES", "CDC", "WHO"), age = NULL,
                           wt = c(0, 200), bmi = c(0, 70), prop_male = 0.5, seed = 1234,
                           covariates = NULL, data = NULL, data_columns = NULL) {
  db <- if (is.character(db) && length(db) == 1) toupper(db) else "NONE"
  db <- switch(db, NONE = "None", NHANES = "NHANES", CDC = "CDC", WHO = "WHO",
               stop("`db` must be one of \"None\", \"NHANES\", \"CDC\" or \"WHO\".", call. = FALSE))
  check_number(n, "n", "a whole number of subjects (>= 1)", min = 1)
  if (n != round(n)) stop("`n` must be a whole number of subjects (>= 1).", call. = FALSE)
  if (n > max_sim_n) {
    message("Sampling ", n, " subjects; the app allows up to ", max_sim_n,
            ". Large populations take longer to simulate and need more memory.")
  }
  range2 <- function(v, nm) {
    if (!is.numeric(v) || length(v) != 2 || any(!is.finite(v)) || v[1] > v[2]) {
      stop("`", nm, "` must be a range c(lower, upper).", call. = FALSE)
    }
    v
  }
  if (db != "None") {
    limits_mo <- db_age_limits(db)
    if (is.null(age)) age <- if (db == "NHANES") c(18, 65) else limits_mo / 12
    age <- range2(age, "age")
    if (age[1] * 12 < limits_mo[1] || age[2] * 12 > limits_mo[2]) {
      stop("The ", db, " database covers ages ", signif(limits_mo[1] / 12, 3), " to ", signif(limits_mo[2] / 12, 3),
           " years; `age` is outside that range.", call. = FALSE)
    }
    range2(wt, "wt"); range2(bmi, "bmi")
    check_number(prop_male, "prop_male", "between 0 and 1", min = 0, max = 1)
  } else {
    age <- c(18, 65)
  }
  pop <- with_preserved_seed(
    sample_age_wt(df_name = db, nsubj = n, lower.agemo = age[1] * 12, upper.agemo = age[2] * 12,
                  lower.wt = wt[1], upper.wt = wt[2], lower.bmi = bmi[1], upper.bmi = bmi[2],
                  prop.male = prop_male, seed.number = seed))
  pop <- as.data.frame(pop)
  if (!is.null(data)) pop <- add_data_covariates(pop, data, data_columns, seed)
  if (!is.null(covariates)) pop <- add_custom_covariates(pop, covariates, seed)
  attr(pop, "mvp_population") <- list(n = n, db = db, age = age, wt = wt, bmi = bmi, prop_male = prop_male,
                                      seed = seed, covariates = covariates,
                                      data_columns = if (!is.null(data)) data_columns)
  pop
}

# Youngest and oldest age (months) in a database of virtual subjects
db_age_limits <- function(db) {
  db_data <- mvp_dataset(switch(db, NHANES = "nhanes.filtered", CDC = "cdc.expand", WHO = "who.expand"))
  range(db_data$AGEMO, na.rm = TRUE)
}

#' A covariate distribution
#'
#' A covariate drawn for each subject of [mvp_population()], as on the app's
#' "Covariate Distributions" tab.
#'
#' @param dist `"normal"`, `"lognormal"`, `"uniform"` or `"binary"`.
#' @param mean,sd Normal: mean and standard deviation.
#' @param gmean,gsd Log-normal: geometric mean (median) and geometric standard
#'   deviation (>= 1), on the normal scale, as in the app.
#' @param min,max Uniform: limits.
#' @param percent,values Binary: percentage of subjects (0-100) with
#'   `values[1]`; the others get `values[2]`.
#'
#' @details Values are rounded to 2 decimals, as in the app. With the same
#'   seed, the first three covariates are the same as the app's covariates 1-3.
#' @returns An object of class `mvp_covariate`.
#' @seealso [mvp_population()]
#' @examples
#' pop <- mvp_population(50, db = "NHANES", seed = 1,
#'   covariates = list(CRCL = mvp_covariate("normal", mean = 110, sd = 20),
#'                     ALB  = mvp_covariate("lognormal", gmean = 40, gsd = 1.1),
#'                     JAPANESE = mvp_covariate("binary", percent = 30)))
#' summary(pop[c("CRCL", "ALB", "JAPANESE")])
#' @export
mvp_covariate <- function(dist = c("normal", "lognormal", "uniform", "binary"), mean = NULL, sd = NULL,
                          gmean = NULL, gsd = NULL, min = NULL, max = NULL, percent = 50, values = c(1, 0)) {
  dist <- match.arg(dist)
  num <- function(v, nm, ok = function(v) TRUE, what = "a number") {
    if (is.null(v) || !is.numeric(v) || length(v) != 1 || !is.finite(v) || !ok(v)) {
      stop("A ", dist, " covariate needs `", nm, "` (", what, ").", call. = FALSE)
    }
    v
  }
  args <- switch(dist,
    normal    = list(mean = num(mean, "mean"), sd = num(sd, "sd", function(v) v >= 0, "a number >= 0")),
    lognormal = list(gmean = num(gmean, "gmean", function(v) v > 0, "a number > 0"),
                     gsd = num(gsd, "gsd", function(v) v >= 1, "a number >= 1")),
    uniform   = {
      lo <- num(min, "min"); hi <- num(max, "max")
      if (lo > hi) stop("A uniform covariate needs `min` <= `max`.", call. = FALSE)
      list(min = lo, max = hi)
    },
    binary    = {
      if (!is.numeric(values) || length(values) != 2) stop("A binary covariate needs two `values`.", call. = FALSE)
      list(percent = num(percent, "percent", function(v) v >= 0 && v <= 100, "between 0 and 100"), values = values)
    })
  structure(c(list(dist = dist), args), class = "mvp_covariate")
}

#' @export
print.mvp_covariate <- function(x, ...) {
  detail <- switch(x$dist,
                   normal    = paste0("mean ", x$mean, ", SD ", x$sd),
                   lognormal = paste0("geometric mean ", x$gmean, ", geometric SD ", x$gsd),
                   uniform   = paste0("from ", x$min, " to ", x$max),
                   binary    = paste0(x$percent, "% ", x$values[1], ", otherwise ", x$values[2]))
  cat("<mvp_covariate>", x$dist, "-", detail, "\n")
  invisible(x)
}

reserved_covariates <- c("AGE", "AGEMO", "SEX", "WT", "HT", "BMI", "BSA", "ID", "USUBJID")

# Names that mrgsolve reads as dosing or time: a covariate called ADDL would add doses
check_dosing_names <- function(names) {
  bad <- names[toupper(names) %in% reserved_dosing_names]
  if (length(bad)) {
    stop("Covariates cannot be named ", paste(bad, collapse = ", "), ": mrgsolve reads these names as dosing ",
         "or time. Use another name.", call. = FALSE)
  }
}

# The app's custom covariates (seed + 10000 * i, values rounded to 2 decimals)
add_custom_covariates <- function(pop, covariates, seed) {
  if (!is.list(covariates) || is.null(names(covariates)) || any(!nzchar(names(covariates))) ||
      !all(vapply(covariates, inherits, logical(1), "mvp_covariate"))) {
    stop("`covariates` must be a named list of mvp_covariate(), ",
         "e.g. list(CRCL = mvp_covariate(\"normal\", mean = 110, sd = 20)).", call. = FALSE)
  }
  nms <- names(covariates)
  if (anyDuplicated(nms)) stop("Covariate names must be different from each other.", call. = FALSE)
  check_dosing_names(nms)
  bad <- intersect(toupper(nms), reserved_covariates)
  if (length(bad)) {
    stop("Covariate names ", paste(bad, collapse = ", "), " are reserved (they come from the databases). ",
         "Use another name, or the `wt`/`age`/`bmi` ranges of mvp_population().", call. = FALSE)
  }
  n <- nrow(pop)
  for (i in seq_along(covariates)) {
    cv <- covariates[[i]]
    pop[[nms[i]]] <- with_preserved_seed({
      set.seed(seed + 10000 * i)
      round(switch(cv$dist,
                   normal    = stats::rnorm(n, mean = cv$mean, sd = cv$sd),
                   lognormal = stats::rlnorm(n, meanlog = log(cv$gmean), sdlog = log(cv$gsd)),
                   uniform   = stats::runif(n, min = cv$min, max = cv$max),
                   binary    = binary_cat_dist(n = n, percent = cv$percent, catvalue1 = cv$values[1],
                                               catvalue2 = cv$values[2])), digits = 2)
    })
  }
  pop
}

# The app's covariates from a dataset (one row per subject, seed + 40000)
add_data_covariates <- function(pop, data, columns, seed) {
  data <- as.data.frame(data)
  if (is.null(columns) || length(columns) == 0) {
    stop("Give the covariate columns to take from `data` in `data_columns`.", call. = FALSE)
  }
  check_columns(data, c("ID", columns))
  columns <- setdiff(columns, "ID")
  subj <- data[!duplicated(data$ID), columns, drop = FALSE]
  subj[] <- lapply(subj, function(v) suppressWarnings(as.numeric(as.character(v))))
  n <- nrow(pop)
  idx <- with_preserved_seed({
    set.seed(seed + 40000)
    sample(seq_len(nrow(subj)), size = n, replace = nrow(subj) != n)
  })
  sampled <- subj[idx, , drop = FALSE]
  rownames(sampled) <- NULL
  replaced <- intersect(names(pop), columns)
  if (length(replaced)) {
    message(paste(replaced, collapse = ", "), " from the database replaced by the values from `data`.")
  }
  pop <- pop[setdiff(names(pop), replaced)]
  cbind(pop, sampled)
}

# Covariate table for run_single_sim(): IDs 1..N
as_population <- function(population) {
  if (is.null(population)) return(NULL)
  if (is.numeric(population) && length(population) == 1) return(mvp_population(population))
  if (!is.data.frame(population) || nrow(population) == 0) {
    stop("`population` must be a number of subjects or a data frame from mvp_population().", call. = FALSE)
  }
  how <- attr(population, "mvp_population")
  population <- as.data.frame(population)
  check_dosing_names(names(population))
  if (!"ID" %in% names(population) || !identical(as.numeric(population$ID), as.numeric(seq_len(nrow(population))))) {
    if ("ID" %in% names(population)) message("`population`: IDs renumbered 1 to ", nrow(population), ".")
    population$ID <- seq_len(nrow(population))
  }
  population <- population[c("ID", setdiff(names(population), "ID"))]
  attr(population, "mvp_population") <- how # how it was sampled, for mvp_open_in_app()
  population
}

# Run code without changing the session's random number state
with_preserved_seed <- function(expr) {
  genv <- globalenv()
  had_seed <- exists(".Random.seed", envir = genv, inherits = FALSE)
  if (had_seed) old_seed <- get(".Random.seed", envir = genv, inherits = FALSE)
  on.exit({
    if (had_seed) {
      assign(".Random.seed", old_seed, envir = genv)
    } else if (exists(".Random.seed", envir = genv, inherits = FALSE)) {
      rm(".Random.seed", envir = genv)
    }
  }, add = TRUE)
  expr
}

#-------------------------------------------------------------------------------
# Simulation
#-------------------------------------------------------------------------------

time_unit_divisor <- function(time_unit) {
  if (is.numeric(time_unit) && length(time_unit) == 1 && time_unit > 0) {
    return(list(divide_by = time_unit, label = "Time"))
  }
  unit <- match.arg(tolower(time_unit), c("hours", "days", "weeks", "months"))
  list(divide_by = c(hours = 1, days = 24, weeks = 168, months = 672)[[unit]], # as in the app (month = 4 weeks)
       label = paste0("Time (", unit, ")"))
}

# TRUE for a $PRED model (no ODEs or compartments)
model_is_pred <- function(mod) {
  code <- tolower(mod@code)
  any(startsWith(code, "$pred") | startsWith(code, "[ pred ]") | startsWith(code, "[pred]"))
}

# The app turns these on when the model code sets D_ / R_ (and there is a dose)
model_infusion_flags <- function(mod, ev, model_dur, model_rate) {
  has_dose <- any(as.data.frame(ev)$amt > 0)
  auto <- function(value, pattern) {
    if (!is.null(value)) return(isTRUE(value))
    has_dose && any(grepl(pattern, mod@code))
  }
  list(model_dur = auto(model_dur, "^\\s*D_"), model_rate = auto(model_rate, "^\\s*R_"))
}

# Settings shared by the simulation functions, checked once
sim_setup <- function(model, dose, times, params, omega = NULL, sigma = NULL, dose_options = NULL,
                      time_unit = "hours") {
  opts <- as_dose_options(dose_options)
  mod  <- set_model_params(as_mvp_model(model), params)
  mod  <- set_model_matrix(mod, omega, "omega")
  mod  <- set_model_matrix(mod, sigma, "sigma")
  pred <- model_is_pred(mod)
  conv <- mw_conversion_factor(opts$mw, opts$mw_factor)
  ev   <- as_mvp_events(dose, mod, pred_model = pred, mw_conversion = conv)
  if (is.null(times)) times <- mvp_times()
  if (!is.numeric(times) || length(times) < 1) stop("`times` must be sampling times, see mvp_times().", call. = FALSE)
  flags <- model_infusion_flags(mod, ev, opts$model_duration, opts$model_rate)
  tu    <- time_unit_divisor(time_unit)
  list(model = mod, events = ev, times = sort(unique(times)), pred_model = pred,
       dose = if (is.null(dose)) NULL else as.data.frame(dose), divide_by = tu$divide_by,
       # kept with the result: bundles, app sessions and the MCP tools read them
       settings = list(wt_based_dosing = opts$weight_based, wt_name = opts$wt_name,
                       model_dur = flags$model_dur, model_rate = flags$model_rate,
                       mw = list(mw = opts$mw, mw_factor = opts$mw_factor, conversion = conv),
                       pred_model = pred, divide_by = tu$divide_by, time_label = tu$label))
}

# Arguments of run_single_sim() / iterate_batch_runs() common to all simulations
run_args <- function(setup, model = setup$model) {
  s <- setup$settings
  list(input_model_object = model, pred_model = setup$pred_model, ev_df = setup$events,
       wt_based_dosing = s$wt_based_dosing, wt_name = s$wt_name, model_dur = s$model_dur, model_rate = s$model_rate,
       sampling_times = setup$times, divide_by = setup$divide_by)
}

# run_single_sim() reports problems as notifications (messages outside the app)
# and returns NULL on failure; turn that into an error with the reason
run_sim_or_stop <- function(...) {
  notes <- character(0)
  out <- withCallingHandlers(
    run_single_sim(...),
    message = function(m) {
      if (grepl("^\\[ERROR\\]", conditionMessage(m))) {
        notes <<- c(notes, sub("^\\[ERROR\\] ", "", trimws(conditionMessage(m))))
        invokeRestart("muffleMessage")
      }
    })
  if (!is.data.frame(out)) {
    stop("The simulation failed", if (length(notes)) paste0(": ", paste(notes, collapse = " ")) else ".", call. = FALSE)
  }
  as.data.frame(out)
}

# The mvp_sim object returned by mvp_simulate(), mvp_sensitivity() and mvp_batch()
new_mvp_sim <- function(data, type, setup, settings, ...) {
  structure(c(list(data = data, type = type, model = setup$model, events = setup$events,
                   times = setup$times, settings = settings, dose = setup$dose), list(...)),
            class = "mvp_sim")
}

#' Simulate a model
#'
#' Simulates a typical subject (no variability), as on the app's Simulation
#' page, or a population with between-subject and residual variability, as on
#' the Variability page.
#'
#' @param model A model from [mvp_model()] (or an mrgsolve model, or a template id).
#' @param dose Dosing from [mvp_dose()] (several combined with `c()`), or an
#'   mrgsolve event object. `NULL` simulates without a dose.
#' @param times Sampling times from [mvp_times()] (default: hourly to 24 h).
#' @param params Named list of parameter values to change, e.g. `list(CL = 3)`.
#' @param population `NULL` (default) for a typical subject without
#'   variability. A number of subjects, or a data frame from
#'   [mvp_population()], for a population simulation with variability; the
#'   population's covariates (e.g. `WT`) replace the model parameters of the
#'   same name.
#' @param omega,sigma Optional changes to the variability: named variances
#'   (diagonal elements), e.g. `c(ECL = 0.1)`, or a full matrix.
#' @param dose_options Options for all doses from [mvp_dose_options()]:
#'   weight-based dosing, conversion by molecular weight, infusion settings in
#'   the model code. `NULL` (default): doses as given.
#' @param seed Random seed for the variability. The random number state of
#'   the R session is left unchanged.
#' @param time_unit Unit of the `TIMEADJ` column and of plot x-axes:
#'   `"hours"` (default), `"days"`, `"weeks"` or `"months"` (4 weeks, as in
#'   the app), or a number to divide the model time by. The model itself runs
#'   in its own time units.
#'
#' @details As in the app, the output has observation records only, and
#'   `TIME` is in model time units. Population simulations use mrgsolve with
#'   5 significant digits.
#'
#' @returns An object of class `mvp_sim`: a list with `data` (the simulated
#'   data frame: `USUBJID`, `ID`, `TIME`, outputs, covariates and `TIMEADJ`),
#'   `type` (`"typical"` or `"population"`), `model`, `events`, `times`,
#'   `settings` and `population`. Printing it shows the dosing, parameters,
#'   sampling, population and variability used. Use [mvp_plot()],
#'   [mvp_exposures()], [mvp_bundle()] or `as.data.frame()`.
#' @seealso [mvp_model()], [mvp_dose()], [mvp_times()], [mvp_population()],
#'   [mvp_plot()], [mvp_exposures()], [mvp_bundle()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   mod <- mvp_model("2cmt", params = list(CL = 3, VC = 10))
#'   sim <- mvp_simulate(mod,
#'     dose       = c(mvp_dose(100), mvp_dose(50, ii = 168, n = 12, start = 168)),
#'     times      = mvp_times(end = 13 * 168, every = 1),
#'     population = mvp_population(100, db = "NHANES", age = c(6, 12), seed = 1000),
#'     time_unit  = "weeks")
#'   sim
#'   mvp_plot(sim, "CP")
#' }
#' }
#' @export
mvp_simulate <- function(model, dose = NULL, times = mvp_times(), params = NULL, population = NULL,
                         omega = NULL, sigma = NULL, dose_options = NULL, seed = 1000, time_unit = "hours") {
  setup <- sim_setup(model, dose, times, params, omega, sigma, dose_options, time_unit)
  pop   <- as_population(population)
  store <- new.env(parent = emptyenv())
  data  <- with_preserved_seed(do.call(run_sim_or_stop, c(run_args(setup), list(
    seed = seed, ext_db = pop, save_events_as = "sim", event_store = store))))
  new_mvp_sim(data, type = if (is.null(pop)) "typical" else "population", setup = setup,
              settings = c(setup$settings, list(seed = seed)), population = pop, events_post = store$sim)
}

#' Single-parameter sensitivity analysis
#'
#' Simulates a typical subject once for each value of one parameter, as on the
#' app's Parameter Sensitivity Analysis page (min / mid / max).
#'
#' @inheritParams mvp_simulate
#' @param param Name of the parameter to vary.
#' @param values Values of `param` to simulate (usually 3: min, mid, max).
#'
#' @returns An `mvp_sim` object of type `"sensitivity"`; `data` has the
#'   columns `.param` and `.value`. Use [mvp_plot()] and [mvp_exposures()].
#' @seealso [mvp_batch()] for all parameters at once (tornado and spider plots).
#' @examples
#' \donttest{
#' if (interactive()) {
#'   mod <- mvp_model("1cmt")
#'   sens <- mvp_sensitivity(mod, "CL", values = c(1, 2, 4),
#'                           dose = mvp_dose(100, ii = 24, n = 7), times = mvp_times(168))
#'   mvp_plot(sens, "CP")
#'   mvp_exposures(sens, "CP")
#' }
#' }
#' @export
mvp_sensitivity <- function(model, param, values, dose = NULL, times = mvp_times(), params = NULL,
                            dose_options = NULL, time_unit = "hours") {
  setup <- sim_setup(model, dose, times, params, dose_options = dose_options, time_unit = time_unit)
  if (!is.character(param) || length(param) != 1 || !param %in% names(mrgsolve::param(setup$model))) {
    stop("`param` must be one of the model's parameters: ", paste(names(mrgsolve::param(setup$model)), collapse = ", "),
         ".", call. = FALSE)
  }
  if (!is.numeric(values) || length(values) < 1 || any(!is.finite(values))) {
    stop("`values` must be finite numbers.", call. = FALSE)
  }
  runs <- with_preserved_seed(lapply(seq_along(values), function(i) { # mrgsim() draws random numbers
    mod_i <- set_model_params(setup$model, stats::setNames(list(values[i]), param))
    out <- do.call(run_sim_or_stop, c(run_args(setup, mod_i), list(nsubj_offset = i - 1)))
    out$.param <- param
    out$.value <- values[i]
    out
  }))
  new_mvp_sim(dplyr::bind_rows(runs), type = "sensitivity", setup = setup,
              settings = c(setup$settings, list(param = param, values = values)))
}

#' Batch sensitivity runs (tornado and spider plots)
#'
#' Simulates a typical subject with each parameter in turn set to a lower and
#' an upper value, as the app's "Batch Run" (Model 1/2 (All Parameters)).
#'
#' @inheritParams mvp_simulate
#' @param include Parameters to vary (default: all parameters of the model).
#' @param exclude Parameters to leave out (the app's "Fix Parameters").
#' @param lower,upper Multipliers of each parameter's value for its lower and
#'   upper bound.
#' @param ranges Optional data frame with columns `Name`, `Lower`, `Upper`
#'   (and optionally `Reference`) giving bounds for some parameters, instead of
#'   the multipliers.
#' @param gradient If `TRUE` (default, as the app's checkbox), also run three
#'   values evenly spaced between the reference and each bound, so spider plots
#'   show the curve between the bounds: 8 runs per parameter instead of 2.
#'   `FALSE` runs the bounds only (enough for tornado plots, and faster).
#'
#' @returns An `mvp_sim` object of type `"batch"`; `data` has the columns
#'   `.desc`, `.cat` (`"Reference"`, `"Lower"`, `"Upper"`, ...),
#'   `.paramname`, `.value` and `.ratio`, and `batch_table` holds the
#'   parameter table used. Use [mvp_plot()] (tornado or spider) and
#'   [mvp_exposures()].
#' @seealso [mvp_sensitivity()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   mod <- mvp_model("1cmt")
#'   b <- mvp_batch(mod, dose = mvp_dose(100, ii = 24, n = 7), times = mvp_times(168),
#'                  exclude = c("WTCL", "WTV"))
#'   mvp_plot(b, "CP", type = "tornado", metric = "AUC")
#' }
#' }
#' @export
mvp_batch <- function(model, dose = NULL, times = mvp_times(), params = NULL, include = NULL, exclude = NULL,
                      lower = 0.5, upper = 1.5, ranges = NULL, gradient = TRUE, dose_options = NULL,
                      time_unit = "hours") {
  setup <- sim_setup(model, dose, times, params, dose_options = dose_options, time_unit = time_unit)
  check_number(lower, "lower", "a positive multiplier", min = 0, above = TRUE)
  check_number(upper, "upper", "a positive multiplier", min = 0, above = TRUE)
  p <- extract_model_params(setup$model)
  all_names <- p$name
  check_names <- function(v, nm) {
    unknown <- setdiff(v, all_names)
    if (length(unknown)) stop("Unknown parameter(s) in `", nm, "`: ", paste(unknown, collapse = ", "), call. = FALSE)
  }
  if (!is.null(include)) { check_names(include, "include"); p <- p[p$name %in% include, ] }
  if (!is.null(exclude)) { check_names(exclude, "exclude"); p <- p[!p$name %in% exclude, ] }
  if (nrow(p) == 0) stop("No parameters left to vary.", call. = FALSE)
  table <- update_batch_run_table(
    data.frame(Name = p$name, Reference = as.character(p$value), Lower = "0", Upper = "0", stringsAsFactors = FALSE),
    lower_multiplier = lower, upper_multiplier = upper)
  table <- batch_table_values(table)
  if (!is.null(ranges)) {
    ranges <- as.data.frame(ranges)
    if (!all(c("Name", "Lower", "Upper") %in% names(ranges))) {
      stop("`ranges` needs columns Name, Lower and Upper.", call. = FALSE)
    }
    check_names(ranges$Name, "ranges")
    i <- match(ranges$Name, table$Name)
    if (anyNA(i)) {
      stop("`ranges` names parameters that are not varied: ", paste(ranges$Name[is.na(i)], collapse = ", "),
           call. = FALSE)
    }
    table$Lower[i] <- ranges$Lower
    table$Upper[i] <- ranges$Upper
    if ("Reference" %in% names(ranges)) table$Reference[i] <- ranges$Reference
  }
  no_weight <- missing_weight(setup$model, setup$settings$wt_based_dosing, setup$settings$wt_name,
                              as.list(as.data.frame(setup$events)))
  if (!is.null(no_weight)) stop(no_weight, call. = FALSE)
  data <- with_preserved_seed(do.call(iterate_batch_runs, c(run_args(setup), list(batch_run_df = table,
                                                                                show_progress = FALSE,
                                                                                gradient = gradient))))
  if (is.null(data) || nrow(data) == 0) stop("The batch runs failed.", call. = FALSE)
  new_mvp_sim(as.data.frame(data), type = "batch", setup = setup,
              settings = c(setup$settings, list(lower = lower, upper = upper, gradient = gradient)),
              batch_table = table)
}

#' @export
print.mvp_sim <- function(x, ...) {
  d <- x$data
  label <- switch(x$type,
                  typical     = "Typical subject (no variability)",
                  population  = "Population simulation (with variability)",
                  sensitivity = paste0("Single-parameter sensitivity: ", x$settings$param, " = ",
                                       paste(signif(x$settings$values, 4), collapse = ", ")),
                  batch       = paste0("Batch sensitivity runs: ", nrow(x$batch_table), " parameters x ",
                                       if (isTRUE(x$settings$gradient)) 8 else 2, " bounds + reference"))
  cat("<mvp_sim>", label, "\n")
  cat("  Subjects/runs:", length(unique(d$ID)), "  Rows:", nrow(d), "\n")
  cat("  Time:", paste(signif(range(d$TIME), 4), collapse = " to "), "(model time units)\n")
  cat("  Outputs:", paste(mrgsolve::outvars(x$model)$capture, collapse = ", "), "\n")
  if (identical(x$type, "population") && ncol(x$population) > 1) {
    cat("  Covariates:", paste(setdiff(names(x$population), "ID"), collapse = ", "), "\n")
  }
  # what was simulated, as the MCP tools report it, so that it can be checked against the request
  if (x$type %in% c("typical", "population")) cat(paste0("  ", mcp_settings_text(x)), sep = "\n")
  cat("  Use mvp_plot(), mvp_exposures(), as.data.frame()",
      if (x$type %in% c("typical", "population")) "or mvp_bundle()", "\n")
  invisible(x)
}

#' @method as.data.frame mvp_sim
#' @export
as.data.frame.mvp_sim <- function(x, ...) x$data

# The output to plot or summarise: `var` if given (checked), else the model's first captured output
default_output <- function(x, var) {
  if (!is.null(var)) {
    if (!var %in% names(x$data)) stop("`var` '", var, "' is not in the simulated data. Outputs: ",
                                      paste(mrgsolve::outvars(x$model)$capture, collapse = ", "), ".", call. = FALSE)
    return(var)
  }
  captures <- mrgsolve::outvars(x$model)$capture
  if (length(captures) == 0) captures <- mrgsolve::outvars(x$model)$cmt
  captures[1]
}

#-------------------------------------------------------------------------------
# Exposures
#-------------------------------------------------------------------------------

#' Exposure metrics
#'
#' Cmin, Cmax, Cavg, Clast, AUC (linear trapezoidal), Tmax and Tmin per subject
#' (or per run) in a time window, from observation records, as in the app's
#' exposure tables. If simulated values are missing (`NA`), AUC and Cavg are
#' too small, and a warning says so.
#'
#' @param x An `mvp_sim` object from [mvp_simulate()], [mvp_sensitivity()] or
#'   [mvp_batch()].
#' @param var Output to summarise (default: the model's first captured output).
#' @param start,end Time window in model time units (default: the whole simulation).
#' @param summarise For a population simulation, `TRUE` returns the median,
#'   mean, 5th and 95th percentiles of each metric across subjects instead of
#'   one row per subject.
#'
#' @returns A data frame. Times (`Tmax`, `Tmin`) are in model time units.
#' @examples
#' \donttest{
#' if (interactive()) {
#'   sim <- mvp_simulate(mvp_model("1cmt"), dose = mvp_dose(100), times = mvp_times(48))
#'   mvp_exposures(sim, "CP", start = 0, end = 24)
#' }
#' }
#' @export
mvp_exposures <- function(x, var = NULL, start = NULL, end = NULL, summarise = FALSE) {
  if (!inherits(x, "mvp_sim")) {
    stop("`x` must be a result of mvp_simulate(), mvp_sensitivity() or mvp_batch().", call. = FALSE)
  }
  var <- default_output(x, var)
  check_number(start, "start", null_ok = TRUE)
  check_number(end, "end", null_ok = TRUE)
  start <- start %||% -Inf
  end   <- end %||% Inf
  if (start > end) stop("`start` must be before `end`.", call. = FALSE)
  if (!any(x$data$TIME >= start & x$data$TIME <= end)) {
    stop("No sampled times between `start` (", start, ") and `end` (", end, "). Sampled times: ",
         paste(signif(range(x$data$TIME), 4), collapse = " to "), ".", call. = FALSE)
  }
  carry <- intersect(c(".param", ".value", ".desc", ".cat", ".paramname", ".ratio"), names(x$data))
  out <- exposures_table(x$data, output_conc = var, start_time = start, end_time = end,
                         carry_out = if (length(carry)) carry else "ID")
  out <- as.data.frame(out)
  out$USUBJID <- as.character(out$USUBJID)
  out$.varname <- var
  if (isTRUE(summarise) && identical(x$type, "population")) {
    metrics <- c("Cmin", "Cmax", "Cavg", "Clast", "AUC", "Tmax", "Tmin")
    out <- do.call(rbind, lapply(metrics, function(m) {
      v <- out[[m]]
      data.frame(metric = m,
                 median = stats::median(v, na.rm = TRUE),
                 mean   = mean(v, na.rm = TRUE),
                 p05    = unname(stats::quantile(v, 0.05, na.rm = TRUE)),
                 p95    = unname(stats::quantile(v, 0.95, na.rm = TRUE)),
                 n      = sum(!is.na(v)), stringsAsFactors = FALSE)
    }))
    out$.varname <- var
  }
  out
}

#-------------------------------------------------------------------------------
# Reproducible bundle
#-------------------------------------------------------------------------------

#' Reproducible bundle
#'
#' Writes the app's reproducible bundle (".zip": the model code, a standalone
#' `simulation.R` script, the dosing events and, for a population, the
#' covariates) for a simulation from [mvp_simulate()]. Give several
#' simulations (e.g. two regimens or two models that were compared) to get one
#' bundle for all of them: a folder per simulation with its own standalone
#' bundle, a `compare.R` script that runs them and redraws the comparison
#' (profiles, exposure table, percentage above a target), and a README that
#' says how the simulations differ.
#'
#' @param x An `mvp_sim` object from [mvp_simulate()], or a named list of them
#'   (as for [mvp_compare()]; unnamed ones become "Model 1", "Model 2", ...).
#' @param file Path of the `.zip` file to write (required; nothing is written
#'   by default).
#' @param var,start,end,target,at Several simulations only: the comparison that
#'   `compare.R` redraws: the output (default: the first output), the exposure
#'   window (default: the whole simulation), a target value and the times at
#'   which to count subjects above it (default: the last sampling time).
#'
#' @returns Invisibly, `file`.
#' @seealso [mvp_compare()], [mvp_target()]
#' @examples
#' \donttest{
#' if (interactive()) {
#'   mod <- mvp_model("1cmt")
#'   sim <- mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(24))
#'   mvp_bundle(sim, file.path(tempdir(), "scenario.zip"))
#'
#'   qd  <- mvp_simulate(mod, dose = mvp_dose(200, ii = 24, n = 7), times = mvp_times(168),
#'                       population = 50)
#'   bid <- mvp_simulate(mod, dose = mvp_dose(100, ii = 12, n = 14), times = mvp_times(168),
#'                       population = 50)
#'   mvp_bundle(list("200 mg QD" = qd, "100 mg BID" = bid), file.path(tempdir(), "comparison.zip"),
#'              start = 144, end = 168, target = 0.5)
#' }
#' }
#' @export
mvp_bundle <- function(x, file, var = NULL, start = NULL, end = NULL, target = NULL, at = NULL) {
  if (!inherits(x, "mvp_sim") && is.list(x)) {
    return(bundle_comparison(x, file, var = var, start = start, end = end, target = target, at = at))
  }
  if (!inherits(x, "mvp_sim") || !x$type %in% c("typical", "population")) {
    stop("`x` must be a result of mvp_simulate().", call. = FALSE)
  }
  if (missing(file)) file <- NULL
  check_file_path(file)
  s <- x$settings
  # a regular grid (as from mvp_times(end, every)) is written as seq(); other times in full
  t_pos   <- x$times[x$times > 0]
  step    <- if (length(t_pos) > 1) t_pos[2] - t_pos[1] else NA
  regular <- !is.na(step) && step > 0 && isTRUE(all.equal(t_pos, seq(step, by = step, length.out = length(t_pos))))
  build_repro_bundle(
    zip_path             = file.path(normalizePath(dirname(file), mustWork = TRUE), basename(file)),
    input_model_object   = x$model,
    event_data_orig      = x$events,
    event_data_post      = x$events_post,
    sampling_times       = x$times,
    custom_sampling_time = !regular,
    tend                 = if (regular) max(t_pos),
    tdelta               = if (regular) step,
    wt_based_dosing      = s$wt_based_dosing,
    wt_name              = s$wt_name,
    mw_checkbox          = !is.null(s$mw$mw),
    mw_value             = s$mw$mw %||% 1,
    mw_multi_factor      = s$mw$mw_factor %||% 1,
    mw_conversion        = s$mw$conversion %||% 1,
    model_dur            = s$model_dur,
    model_rate           = s$model_rate,
    pred_model           = s$pred_model,
    covariate_db         = x$population,
    seed                 = s$seed)
  invisible(file)
}
