# Your own models: mrgsolve code or files, NONMEM control streams (translated with
# nonmem2mrgsolve or an AI model, using the app's prompts) and compile errors an
# assistant can act on. Used by mvp_model(), mvp_translate() and the MCP tools.

#-------------------------------------------------------------------------------
# Reading model files
#-------------------------------------------------------------------------------

# Blocks that only one of the two languages has ($PROB, $PK, $PRED, $THETA, $OMEGA, $SIGMA
# and $TABLE exist in both)
nonmem_only_blocks   <- "^\\s*\\$(INPUT|DATA|EST|ESTIMATION|ESTIMATE|SUBR|SUBROUTINES?|COV|COVARIANCE|SIM|SIMULATION|DES|MODEL)\\b"
mrgsolve_only_blocks <- "^\\s*(\\$|\\[\\s*)(PARAM|CMT|INIT|ODE|MAIN|CAPTURE|GLOBAL|SET|PLUGIN|FIXED)\\b"

# `x <- value` or `x = value` (a call such as `pkg::fun()` has a call, not a name, as its function)
is_assignment <- function(e) {
  is.call(e) && is.name(e[[1]]) && as.character(e[[1]]) %in% c("<-", "=") && length(e) == 3
}

# The string assigned to `model_code` in the app's editor format (MVPapp's code
# downloads and saved editor contents), read without evaluating the file
app_editor_code <- function(text) {
  exprs <- tryCatch(parse(text = text, keep.source = FALSE), error = function(e) NULL)
  for (e in exprs) {
    if (is_assignment(e) && identical(as.character(e[[2]]), "model_code") &&
        is.character(e[[3]]) && length(e[[3]]) == 1) {
      return(e[[3]])
    }
  }
  NULL
}

# What a model file holds: mrgsolve code, a NONMEM control stream, or a document
# (a paper, a model description) that needs translating
read_model_file <- function(path) {
  path <- path.expand(path)
  if (!file.exists(path)) stop("File not found: ", path, call. = FALSE)
  ext <- tolower(tools::file_ext(path))
  if (ext == "pdf") {
    rlang::check_installed("pdftools", reason = "to read PDF files.")
    return(list(kind = "document", text = paste(pdftools::pdf_text(path), collapse = "\n\n"), path = path))
  }
  if (ext %in% c("doc", "xls", "xlsx", "ppt", "pptx", "msg")) {
    stop("MVPapp cannot read .", ext, " files directly. Save the model description as PDF, Word (.docx) or text ",
         "(or paste it into the chat).", call. = FALSE)
  }
  # Word files (often supplementary material with the model code): their text, classified by content
  text <- if (ext == "docx") docx_text(path) else paste(readLines(path, warn = FALSE), collapse = "\n")
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  editor <- app_editor_code(text)
  if (!is.null(editor)) return(list(kind = "mrgsolve", code = editor, path = path))
  is_nonmem   <- any(grepl(nonmem_only_blocks, lines, ignore.case = TRUE))
  is_mrgsolve <- any(grepl(mrgsolve_only_blocks, lines, ignore.case = TRUE))
  if (model_kind_from_name(path) == "nonmem" || ext == "nmctl" || (is_nonmem && !is_mrgsolve)) {
    # NONMEM code inside a Word file is translated by the AI model, not by nonmem2mrgsolve
    return(list(kind = "nonmem", text = text, path = path, embedded = ext == "docx"))
  }
  if (ext == "cpp" || is_mrgsolve) {
    return(list(kind = "mrgsolve", code = text, path = path))
  }
  list(kind = "document", text = text, path = path)
}

# TRUE when NONMEM files can be translated without an AI model
has_nonmem2mrgsolve <- function() requireNamespace("nonmem2mrgsolve", quietly = TRUE)

# The .ext file next to a NONMEM control stream (same folder and name)
find_ext_file <- function(control_file, ext_file = NULL) {
  if (!is.null(ext_file)) {
    ext_file <- path.expand(ext_file)
    if (!file.exists(ext_file)) stop("File not found: ", ext_file, call. = FALSE)
    return(ext_file)
  }
  candidate <- paste0(tools::file_path_sans_ext(path.expand(control_file)), ".ext")
  if (file.exists(candidate)) candidate else NULL
}

#' Final parameter estimates of a NONMEM run
#'
#' Reads the final estimates (THETA, OMEGA, SIGMA) from a NONMEM `.ext` file,
#' e.g. to check a model translated to mrgsolve.
#'
#' @param ext_file Path to a NONMEM `.ext` file.
#' @returns A data frame with `name` (e.g. `THETA1`, `OMEGA(1,1)`), `value` and
#'   `fixed`, from the last estimation step. Zero off-diagonal elements are left
#'   out.
#' @seealso [mvp_model()]
#' @examples
#' ext <- tempfile(fileext = ".ext")
#' writeLines(c("TABLE NO.     1: First Order Conditional Estimation",
#'              " ITERATION THETA1 THETA2 OMEGA(1,1) OMEGA(2,1) OMEGA(2,2) SIGMA(1,1) OBJ",
#'              "  -1000000000 2.5E+00 3.0E+01 9.0E-02 0.0E+00 4.0E-02 1.0E-02 100.0",
#'              "  -1000000006 0 1 0 1 0 0 0"), ext)
#' mvp_nonmem_estimates(ext)
#' @export
mvp_nonmem_estimates <- function(ext_file) {
  if (!file.exists(path.expand(ext_file))) stop("File not found: ", ext_file, call. = FALSE)
  lines  <- readLines(path.expand(ext_file), warn = FALSE)
  starts <- grep("^TABLE NO\\.", lines)
  if (length(starts)) lines <- lines[(max(starts) + 1):length(lines)] # the last estimation step
  tab <- utils::read.table(text = lines, header = TRUE, check.names = FALSE)
  final <- tab[tab$ITERATION == -1000000000, , drop = FALSE]
  if (nrow(final) == 0) stop("No final estimates (ITERATION -1000000000) in ", ext_file, call. = FALSE)
  fix_row <- tab[tab$ITERATION == -1000000006, , drop = FALSE]
  cols <- setdiff(names(tab), c("ITERATION", "OBJ"))
  out <- data.frame(name = cols, value = unlist(final[1, cols]),
                    fixed = if (nrow(fix_row)) unlist(fix_row[1, cols]) == 1 else NA, stringsAsFactors = FALSE)
  is_offdiag <- grepl("^(OMEGA|SIGMA)\\((\\d+),(\\d+)\\)$", out$name) &
    sub("^.*\\((\\d+),.*$", "\\1", out$name) != sub("^.*,(\\d+)\\)$", "\\1", out$name)
  out <- out[!(is_offdiag & out$value == 0), , drop = FALSE]
  rownames(out) <- NULL
  out
}

# NONMEM estimates next to the values in an mrgsolve model, matched by value
compare_with_nonmem <- function(mod, estimates) {
  p  <- unlist(as.list(mrgsolve::param(mod)))
  om <- matrix_with_labels(mrgsolve::omat(mod))
  sg <- matrix_with_labels(mrgsolve::smat(mod))
  candidates <- function(name) {
    if (startsWith(name, "THETA")) return(p)
    m <- if (startsWith(name, "OMEGA")) om else sg
    if (length(m) == 0) return(numeric(0))
    ij <- as.integer(regmatches(name, gregexpr("\\d+", name))[[1]])
    if (length(ij) == 2 && max(ij) <= nrow(m)) {
      v <- m[ij[1], ij[2]]
      lab <- rownames(m)
      return(stats::setNames(v, if (is.null(lab)) paste0("[", ij[1], ",", ij[2], "]") else
        if (ij[1] == ij[2]) lab[ij[1]] else paste0(lab[ij[1]], ",", lab[ij[2]])))
    }
    numeric(0)
  }
  matched <- vapply(seq_len(nrow(estimates)), function(i) {
    cand <- candidates(estimates$name[i])
    hit  <- cand[abs(cand - estimates$value[i]) <= 1e-6 + 1e-4 * abs(estimates$value[i])]
    if (length(hit)) paste(names(hit), collapse = " / ") else "NOT FOUND"
  }, character(1))
  data.frame(nonmem = estimates$name, estimate = estimates$value, fixed = estimates$fixed,
             mrgsolve = matched, stringsAsFactors = FALSE)
}

#-------------------------------------------------------------------------------
# Compiling, with the compiler's errors
#-------------------------------------------------------------------------------

compiler_errors <- function(stderr) {
  lines <- unlist(strsplit(paste(stderr, collapse = "\n"), "\n", fixed = TRUE))
  lines <- lines[nzchar(trimws(lines)) & !grepl("^using C\\+\\+ compiler|^make: \\*\\*\\*|^make\\[", lines)]
  if (length(lines) == 0) "the model build step failed (no compiler message)" else paste(lines, collapse = "\n")
}

# mrgsolve::mcode() that reports compiler errors and mrgsolve's warnings (e.g. an
# unknown block) in its error message / as warnings
compile_model_code <- function(name, code, quiet = TRUE) {
  # compiled in the MCP server's helper session on Windows (see helper_start()), then loaded here
  built <- in_helper(function(name, code, quiet, soloc) {
    warns <- character(0)
    res <- withCallingHandlers(
      tryCatch(mrgsolve::mcode(name, code, quiet = quiet, recover = TRUE, soloc = soloc), error = function(e) e),
      warning = function(w) {
        warns <<- c(warns, conditionMessage(w))
        invokeRestart("muffleWarning")
      },
      message = function(m) if (quiet) invokeRestart("muffleMessage"))
    list(res = res, warns = warns)
  }, list(name = name, code = code, quiet = quiet, soloc = getOption("mrgsolve.soloc", tempdir())))
  res   <- built$res
  warns <- built$warns
  if (!is.null(.mvp_state$helper) && mrgsolve::is.mrgmod(res)) mrgsolve::loadso(res)
  if (inherits(res, "error")) {
    stop(structure(class = c("mvp_compile_error", "error", "condition"),
                   list(message = paste0("The model did not compile: ", conditionMessage(res)),
                        call = NULL, details = conditionMessage(res))))
  }
  if (!mrgsolve::is.mrgmod(res)) {
    # mrgsolve puts a placeholder in stderr when the build wrote nothing there: then stdout says why
    stderr  <- res$out$stderr[!grepl("could not be recovered", res$out$stderr, fixed = TRUE)]
    details <- compiler_errors(c(stderr, if (!length(stderr)) res$out$stdout[!grepl("could not be recovered",
                                                                                      res$out$stdout, fixed = TRUE)]))
    stop(structure(class = c("mvp_compile_error", "error", "condition"),
                   list(message = paste0("The model did not compile:\n", details), call = NULL, details = details)))
  }
  for (w in unique(warns)) warning(w, call. = FALSE)
  res
}

#-------------------------------------------------------------------------------
# Translation
#-------------------------------------------------------------------------------

# Translates a NONMEM control stream to mrgsolve code with 'nonmem2mrgsolve',
# using the final estimates in its .ext file (default: same name, same folder),
# as the app does when both files are uploaded. Used by mvp_model().
translate_nonmem <- function(file, ext_file = NULL) {
  rlang::check_installed("nonmem2mrgsolve",
                         reason = "to translate NONMEM models (see https://stevechoy.r-universe.dev).")
  if (!file.exists(path.expand(file))) stop("File not found: ", file, call. = FALSE)
  ext <- find_ext_file(file, ext_file)
  if (is.null(ext)) {
    stop("No .ext file found for ", basename(file), ". nonmem2mrgsolve needs the run's .ext file (final estimates); ",
         "give it with `ext_file`, or translate with an AI model (mvp_translate()).", call. = FALSE)
  }
  work_dir <- tempfile("nonmem2mrgsolve-")
  dir.create(work_dir)
  on.exit(unlink(work_dir, recursive = TRUE), add = TRUE)
  file.copy(path.expand(file), file.path(work_dir, "model.ctl"))
  file.copy(ext, file.path(work_dir, "model.ext"))
  out <- tryCatch(nonmem2mrgsolve::nonmem2mrgsolve(filename = "model", dir = work_dir, write = FALSE),
                  error = function(e) stop("nonmem2mrgsolve could not translate ", basename(file), ": ",
                                           conditionMessage(e), call. = FALSE))
  paste(if (is.data.frame(out)) out[[1]] else unlist(out), collapse = "\n")
}

# The task for a file attached to an AI chat (the AI model reads it itself),
# by kind from its name, with the app's file conventions
attachment_task <- function(attachment, target = "mrgsolve") {
  where <- paste0("'", attachment, "', which the user attached to (or pasted into) this conversation")
  switch(model_kind_from_name(attachment),
    nonmem = paste0(
      "The model to translate is the NONMEM control stream ", where, ". Translate it to ", target_label(target),
      if (target == "mrgsolve") {
        " ($PK to $MAIN, $DES or the ADVAN/TRANS to $ODE or the matching compartments, $ERROR to $TABLE)"
      },
      ". Use the final parameter ",
      "estimates from the run's .ext or .lst file if that is attached too, not the initial estimates in $THETA, ",
      "$OMEGA and $SIGMA. If it is not attached, use the initial estimates, say so plainly, and ask the user for ",
      "the .ext file (or the final estimates) to rerun with."),
    paste0(
      "The model to translate is in ", where, ". Translate the model it describes. ",
      "Read all of it, including tables, equations, figures and supplementary material, and use the final ",
      "parameter estimates it reports. If the file describes several models, translate the final model unless ",
      "the user said otherwise."))
}

# Languages the app's AI translation writes; only mrgsolve runs in MVPapp
translation_targets <- c(mrgsolve = "mrgsolve", nonmem = "NONMEM", rxode2 = "rxode2")
# Display name of a translation target
target_label <- function(target) unname(translation_targets[[target]])
# File extension for saving translated code
target_ext <- function(target) switch(target, mrgsolve = "cpp", nonmem = "ctl", rxode2 = "R")

# Checks NONMEM or rxode2 code written by an AI model (MVPapp cannot run either):
# NONMEM, the blocks a control stream needs; rxode2, that it parses as R with
# ini() and model() blocks and, with rxode2 installed, that rxode2 accepts it.
# Returns list(ok, checked, errors).
check_translation <- function(code, target) {
  code <- paste(code, collapse = "\n")
  if (target == "nonmem") {
    has <- function(block) grepl(paste0("(^|\n)\\s*\\$", block), code, ignore.case = TRUE)
    missing <- c(if (!has("PROB")) "$PROBLEM", if (!has("PK") && !has("PRED")) "$PK (or $PRED)",
                 if (!has("THETA")) "$THETA", if (!has("ERROR") && !has("PRED")) "$ERROR")
    return(list(ok = !length(missing),
                checked = "the control stream has $PROBLEM, $PK or $PRED, $ERROR and $THETA (NONMEM itself is not run)",
                errors = if (length(missing)) paste("missing", paste(missing, collapse = ", "))))
  }
  exprs <- tryCatch(parse(text = code, keep.source = FALSE), error = function(e) e)
  if (inherits(exprs, "error")) {
    return(list(ok = FALSE, errors = paste("the code is not valid R:", conditionMessage(exprs))))
  }
  calls <- all.names(exprs)
  if (!all(c("ini", "model") %in% calls) || !"function" %in% calls) {
    return(list(ok = FALSE, errors = "an rxode2 model is an R function with an ini({...}) and a model({...}) block"))
  }
  if (!requireNamespace("rxode2", quietly = TRUE)) {
    return(list(ok = TRUE, checked = paste("the code parses as an R function with ini() and model() blocks",
                                           "(rxode2 is not installed here, so rxode2 did not check it)")))
  }
  # the model function: `function(...)` or `name <- function(...)`. Only that expression is evaluated (other
  # top-level code is not run), but rxode2::rxode2() then calls the function, so its body runs: like compiling
  # mrgsolve code, checking rxode2 code runs it on this computer (see "Model code" in ?mvp_mcp_tools).
  is_fun <- function(e) is.call(e) && identical(e[[1]], as.name("function"))
  defs <- Filter(Negate(is.null), lapply(exprs, function(e) {
    if (is_fun(e)) e else if (is_assignment(e) && is_fun(e[[3]])) e[[3]]
  }))
  if (!length(defs)) return(list(ok = FALSE, errors = "no model function (function() { ini(...); model(...) }) found"))
  fun <- eval(defs[[length(defs)]], envir = new.env(parent = globalenv()))
  problem <- in_helper(function(fun) {   # rxode2 compiles the model: in the MCP server's helper on Windows
    res <- tryCatch(suppressMessages(rxode2::rxode2(fun)), error = function(e) e)
    if (inherits(res, "error")) conditionMessage(res) else NULL
  }, list(fun = fun))
  if (!is.null(problem)) {
    return(list(ok = FALSE, errors = paste("rxode2 did not accept it:", problem)))
  }
  list(ok = TRUE, checked = "rxode2 read the model without errors")
}

# The app's AI translation prompts for a target (and mrgsolve's refine prompts), from prompts.R
# or the user's own prompts file
load_prompts <- function(prompts_path = NULL, target = "mrgsolve") {
  path <- prompts_path %||% system.file("shiny", "prompts.R", package = "MVPapp")
  if (!file.exists(path)) stop("Prompts file not found: ", path, call. = FALSE)
  env <- new.env(parent = baseenv())
  sys.source(path, envir = env)
  needed <- paste0(target, "_translation_", c("system_prompt", "long_user_prompt"))
  if (target == "mrgsolve") needed <- c(needed, "mrgsolve_refine_system_prompt", "mrgsolve_refine_long_user_prompt")
  missing <- needed[!vapply(needed, exists, logical(1), envir = env, inherits = FALSE)]
  if (length(missing)) {
    stop("The prompts file ", path, " does not define: ", paste(missing, collapse = ", "), call. = FALSE)
  }
  list(translate = llm_prompts(paste0(target, "_translation"), env),
       refine    = if (target == "mrgsolve") llm_prompts("mrgsolve_refine", env))
}

#' Prompts for translating a model with an AI model
#'
#' The app's AI-translation prompts (from `prompts.R`, or your own prompts
#' file), filled in for a model file, for a model description given as text, for
#' a document attached to an AI chat, or for fixing code that did not compile.
#' Use them with any AI model; [mvp_translate()] does the whole loop with an
#' 'ellmer' chat, and the MCP tools give them to the assistant. Translations
#' are to mrgsolve by default (the language MVPapp simulates with); the app's
#' NONMEM and rxode2 prompts are used with `target`.
#'
#' @param file Path to the model to translate: a NONMEM control stream, a PDF or
#'   text file describing the model.
#' @param text Instead of `file`: the model description (or NONMEM code) as
#'   text, e.g. pasted from a paper.
#' @param attachment Instead of `file`: the name of a document attached to the
#'   AI chat (e.g. `"Smith2021.pdf"`). The prompt then asks the AI model to
#'   translate that attachment, which it reads itself (tables and figures
#'   included); nothing is read from disk.
#' @param code,error For fixing code instead: the mrgsolve code and the
#'   compiler's error message (from [mvp_model()]). mrgsolve only.
#' @param ext_file For a NONMEM model: its `.ext` file (default: found next to
#'   `file`). Its final estimates are added to the prompt, so the translation
#'   uses them instead of the initial estimates.
#' @param prompts_path Path to an R file defining the prompts, as in
#'   [run_mvp()]. Default: the prompts installed with MVPapp.
#' @param target The language to translate to: `"mrgsolve"` (default),
#'   `"nonmem"` or `"rxode2"`. MVPapp can only load and simulate mrgsolve
#'   models; NONMEM and rxode2 code is for use elsewhere.
#'
#' @returns A list of class `mvp_prompt` with `system` (the system prompt),
#'   `user` (the user message, with the file contents or the code and error)
#'   and `target`.
#' @seealso [mvp_translate()]
#' @examples
#' ctl <- tempfile(fileext = ".ctl")
#' writeLines(c("$PROBLEM one compartment", "$INPUT ID TIME AMT DV", "$SUBROUTINE ADVAN1 TRANS2",
#'              "$PK", "CL = THETA(1)*EXP(ETA(1))", "V = THETA(2)", "S1 = V",
#'              "$ERROR", "Y = F*(1 + EPS(1))", "$THETA 2 20", "$OMEGA 0.09", "$SIGMA 0.01"), ctl)
#' p <- mvp_translation_prompt(ctl)
#' cat(substr(p$user, 1, 200))
#' p_rx <- mvp_translation_prompt(ctl, target = "rxode2")   # the app's rxode2 prompts
#' @export
mvp_translation_prompt <- function(file = NULL, code = NULL, error = NULL, ext_file = NULL, prompts_path = NULL,
                                   text = NULL, attachment = NULL, target = c("mrgsolve", "nonmem", "rxode2")) {
  target  <- match.arg(target)
  prompts <- load_prompts(prompts_path, target)
  prompt  <- function(system, user, task) {
    structure(list(system = system, user = user, task = task, target = target), class = "mvp_prompt")
  }
  if (!is.null(code)) {
    if (target != "mrgsolve") stop("Fixing code that did not compile is for mrgsolve code only.", call. = FALSE)
    if (is.null(error)) stop("Give the compiler's `error` with the `code` to fix.", call. = FALSE)
    user <- paste0(prompts$refine$long, "\n\n<model_code>\n", paste(code, collapse = "\n"), "\n</model_code>\n\n",
                   "<error_message>\n", paste(error, collapse = "\n"), "\n</error_message>")
    return(prompt(prompts$refine$system, user, "refine"))
  }
  if (!is.null(attachment)) {
    if (target == "nonmem" && model_kind_from_name(attachment) == "nonmem") {
      stop("'", attachment, "' is NONMEM code already.", call. = FALSE)
    }
    user <- paste0(prompts$translate$long, "\n\n", attachment_task(attachment, target))
    return(prompt(prompts$translate$system, user, "translate"))
  }
  if (!is.null(text)) {
    user <- paste0(prompts$translate$long, "\n\n<model_file name=\"model description\">\n",
                   paste(text, collapse = "\n"), "\n</model_file>")
    return(prompt(prompts$translate$system, user, "translate"))
  }
  if (is.null(file)) {
    stop("Give the model `file`, `text` or `attachment` to translate (or `code` and `error` to fix).", call. = FALSE)
  }
  m <- read_model_file(file)
  if (m$kind == "mrgsolve" && target == "mrgsolve") {
    stop(basename(file), " is already mrgsolve code: load it with mvp_model(file = ...).", call. = FALSE)
  }
  if (m$kind == "nonmem" && target == "nonmem" && !isTRUE(m$embedded)) {
    stop(basename(file), " is NONMEM code already.", call. = FALSE)
  }
  user <- paste0(prompts$translate$long, "\n\n<model_file name=\"", basename(file), "\">\n", m$text, "\n</model_file>")
  if (m$kind == "nonmem") {
    ext <- find_ext_file(file, ext_file)
    if (!is.null(ext)) {
      est <- mvp_nonmem_estimates(ext)
      user <- paste0(user, "\n\n<final_estimates file=\"", basename(ext), "\">\n",
                     paste(utils::capture.output(print(est, row.names = FALSE)), collapse = "\n"),
                     "\n</final_estimates>\nUse these final estimates (not the initial estimates in $THETA, $OMEGA ",
                     "and $SIGMA) as the parameter values and variances of the ", target_label(target), " model.")
    }
  }
  prompt(prompts$translate$system, user, "translate")
}

#' @export
print.mvp_prompt <- function(x, ...) {
  cat("<mvp_prompt>", if (identical(x$task, "refine")) "fix code that did not compile"
                      else paste("translate to", target_label(x$target %||% "mrgsolve")), "\n")
  cat("System prompt:", nchar(x$system), "characters. User message:", nchar(x$user), "characters.\n")
  cat("Use x$system and x$user with your AI model, or let mvp_translate() do it.\n")
  invisible(x)
}

#' Translate a model to mrgsolve with an AI model
#'
#' The app's AI translation from R: sends a model file (a NONMEM control
#' stream, or a PDF or text file describing a model) to an AI model through an
#' 'ellmer' chat, compiles the answer, and sends the compiler's errors back for
#' fixing (up to `max_retries` times), with the app's prompts.
#'
#' @param file Path to the model to translate.
#' @param chat An 'ellmer' chat, e.g. `ellmer::chat_anthropic()` (with your API
#'   key set up as for 'ellmer'). It uses the provider's default model unless you
#'   choose one, e.g. `ellmer::chat_anthropic(model = "...")`; any temperature is
#'   set in the chat as well (`params = ellmer::params(temperature = 0)`).
#' @param ext_file For a NONMEM model: its `.ext` file (default: found next to
#'   `file`), whose final estimates are used.
#' @param max_retries Attempts to fix code that does not compile.
#' @param params Optional parameter values to set after translating.
#' @param prompts_path Path to your own prompts file (default: MVPapp's).
#' @param quiet If `FALSE`, report each step.
#'
#' @details Check the translation before using it: print `mvp_params(mod)` and
#'   the code (`mrgsolve::see(mod)`), and compare with the source. For a NONMEM
#'   model with an `.ext` file and the 'nonmem2mrgsolve' package installed,
#'   [mvp_model()] translates without an AI model.
#'
#' @returns A compiled model, as from [mvp_model()]. The translated code is in
#'   `attr(mod, "mrgsolve_code")`.
#' @seealso [mvp_model()], [mvp_translation_prompt()]
#' @examples
#' \donttest{
#' if (interactive() && requireNamespace("ellmer", quietly = TRUE)) {
#'   mod <- mvp_translate("run1.ctl", chat = ellmer::chat_anthropic())
#'   mvp_params(mod)
#' }
#' }
#' @export
mvp_translate <- function(file, chat, ext_file = NULL, max_retries = 3, params = NULL, prompts_path = NULL,
                          quiet = FALSE) {
  rlang::check_installed("ellmer", reason = "to translate with an AI model.")
  if (!inherits(chat, "Chat")) stop("`chat` must be an ellmer chat, e.g. ellmer::chat_anthropic().", call. = FALSE)
  say <- function(...) if (!quiet) message(...)
  p <- mvp_translation_prompt(file, ext_file = ext_file, prompts_path = prompts_path)
  chat$set_system_prompt(p$system)
  say("Translating ", basename(file), " ...")
  code <- trimws(unescape_editor_string(clean_llm_response(chat$chat(p$user, echo = "none"))))
  for (attempt in 0:max_retries) {
    mod <- tryCatch(mvp_model(code = code, params = params), mvp_compile_error = function(e) e)
    if (mrgsolve::is.mrgmod(mod)) {
      say("Compiled", if (attempt > 0) paste0(" after ", attempt, " fix(es)"),
          ". Check the translation: mvp_params() and mrgsolve::see().")
      attr(mod, "mrgsolve_code") <- code
      return(mod)
    }
    if (attempt == max_retries) break
    say("Did not compile; asking for a fix (", attempt + 1, " of ", max_retries, ") ...")
    fix <- mvp_translation_prompt(code = code, error = mod$details, prompts_path = prompts_path)
    chat$set_system_prompt(fix$system)
    code <- trimws(unescape_editor_string(clean_llm_response(chat$chat(fix$user, echo = "none"))))
  }
  stop("The translation did not compile after ", max_retries, " fixes. Last error:\n", mod$details,
       "\n\nLast code:\n", code, call. = FALSE)
}
