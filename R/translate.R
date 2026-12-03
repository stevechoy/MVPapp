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

# The string assigned to `model_code` in the app's editor format (MVPapp's code
# downloads and saved editor contents), read without evaluating the file
app_editor_code <- function(text) {
  exprs <- tryCatch(parse(text = text, keep.source = FALSE), error = function(e) NULL)
  for (e in exprs) {
    if (is.call(e) && as.character(e[[1]]) %in% c("<-", "=") && identical(as.character(e[[2]]), "model_code") &&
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
#' @seealso [mvp_translate_nonmem()], [mvp_model()]
#' @examples
#' ext <- tempfile(fileext = ".ext")
#' writeLines(c("TABLE NO.     1: First Order Conditional Estimation: Goal Function=MINIMUM VALUE OF OBJECTIVE FUNCTION",
#'              " ITERATION    THETA1       THETA2       OMEGA(1,1)   OMEGA(2,1)   OMEGA(2,2)   SIGMA(1,1)   OBJ",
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
  warns <- character(0)
  res <- withCallingHandlers(
    tryCatch(mrgsolve::mcode(name, code, quiet = quiet, recover = TRUE), error = function(e) e),
    warning = function(w) {
      warns <<- c(warns, conditionMessage(w))
      invokeRestart("muffleWarning")
    },
    message = function(m) if (quiet) invokeRestart("muffleMessage"))
  if (inherits(res, "error")) {
    stop(structure(class = c("mvp_compile_error", "error", "condition"),
                   list(message = paste0("The model did not compile: ", conditionMessage(res)),
                        call = NULL, details = conditionMessage(res))))
  }
  if (!mrgsolve::is.mrgmod(res)) {
    details <- compiler_errors(res$out$stderr)
    stop(structure(class = c("mvp_compile_error", "error", "condition"),
                   list(message = paste0("The model did not compile:\n", details), call = NULL, details = details)))
  }
  for (w in unique(warns)) warning(w, call. = FALSE)
  res
}

#-------------------------------------------------------------------------------
# Translation
#-------------------------------------------------------------------------------

#' Translate a NONMEM model to mrgsolve with nonmem2mrgsolve
#'
#' Translates a NONMEM control stream to mrgsolve code with the
#' 'nonmem2mrgsolve' package, using the final estimates in its `.ext` file, as
#' the app does when both files are uploaded. No AI model is involved.
#'
#' @param file Path to the NONMEM control stream (`.ctl` or `.mod`).
#' @param ext_file Path to the `.ext` file. Default: the file with the same name
#'   and the `.ext` extension in the same folder.
#'
#' @returns The mrgsolve code (a string), for [mvp_model()] (`code = `).
#' @seealso [mvp_model()], which does this for you when given a control stream
#'   with an `.ext` file; [mvp_translate()] for translation with an AI model.
#' @examples
#' \donttest{
#' if (interactive() && requireNamespace("nonmem2mrgsolve", quietly = TRUE)) {
#'   code <- mvp_translate_nonmem("run1.ctl") # uses run1.ext
#'   mod  <- mvp_model(code = code)
#' }
#' }
#' @export
mvp_translate_nonmem <- function(file, ext_file = NULL) {
  rlang::check_installed("nonmem2mrgsolve", reason = "to translate NONMEM models (see https://stevechoy.r-universe.dev).")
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
attachment_task <- function(attachment) {
  where <- paste0("'", attachment, "', which the user attached to (or pasted into) this conversation")
  switch(model_kind_from_name(attachment),
    nonmem = paste0(
      "The model to translate is the NONMEM control stream ", where, ". Translate it to mrgsolve ($PK to $MAIN, ",
      "$DES or the ADVAN/TRANS to $ODE or the matching compartments, $ERROR to $TABLE). Use the final parameter ",
      "estimates from the run's .ext or .lst file if that is attached too, not the initial estimates in $THETA, ",
      "$OMEGA and $SIGMA. If it is not attached, use the initial estimates, say so plainly, and ask the user for ",
      "the .ext file (or the final estimates) to rerun with."),
    paste0(
      "The model to translate is in ", where, ". Translate the model it describes. ",
      "Read all of it, including tables, equations, figures and supplementary material, and use the final ",
      "parameter estimates it reports. If the file describes several models, translate the final model unless ",
      "the user said otherwise."))
}

load_prompts <- function(prompts_path = NULL) {
  path <- prompts_path %||% system.file("shiny", "prompts.R", package = "MVPapp")
  if (!file.exists(path)) stop("Prompts file not found: ", path, call. = FALSE)
  env <- new.env(parent = baseenv())
  sys.source(path, envir = env)
  needed <- c("mrgsolve_translation_system_prompt", "mrgsolve_translation_long_user_prompt",
              "mrgsolve_refine_system_prompt", "mrgsolve_refine_long_user_prompt")
  missing <- needed[!vapply(needed, exists, logical(1), envir = env, inherits = FALSE)]
  if (length(missing)) stop("The prompts file ", path, " does not define: ", paste(missing, collapse = ", "), call. = FALSE)
  list(translate = llm_prompts("mrgsolve_translation", env), refine = llm_prompts("mrgsolve_refine", env))
}

#' Prompts for translating a model to mrgsolve with an AI model
#'
#' The app's AI-translation prompts (from `prompts.R`, or your own prompts
#' file), filled in for a model file, for a model description given as text, for
#' a document attached to an AI chat, or for fixing code that did not compile.
#' Use them with any AI model; [mvp_translate()] does the whole loop with an
#' 'ellmer' chat, and the MCP tools give them to the assistant.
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
#'   compiler's error message (from [mvp_model()]).
#' @param ext_file For a NONMEM model: its `.ext` file (default: found next to
#'   `file`). Its final estimates are added to the prompt, so the translation
#'   uses them instead of the initial estimates.
#' @param prompts_path Path to an R file defining the prompts, as in
#'   [run_mvp()]. Default: the prompts installed with MVPapp.
#'
#' @returns A list of class `mvp_prompt` with `system` (the system prompt) and
#'   `user` (the user message, with the file contents or the code and error).
#' @seealso [mvp_translate()]
#' @examples
#' ctl <- tempfile(fileext = ".ctl")
#' writeLines(c("$PROBLEM one compartment", "$INPUT ID TIME AMT DV", "$SUBROUTINE ADVAN1 TRANS2",
#'              "$PK", "CL = THETA(1)*EXP(ETA(1))", "V = THETA(2)", "S1 = V",
#'              "$ERROR", "Y = F*(1 + EPS(1))", "$THETA 2 20", "$OMEGA 0.09", "$SIGMA 0.01"), ctl)
#' p <- mvp_translation_prompt(ctl)
#' cat(substr(p$user, 1, 200))
#' @export
mvp_translation_prompt <- function(file = NULL, code = NULL, error = NULL, ext_file = NULL, prompts_path = NULL,
                                   text = NULL, attachment = NULL) {
  prompts <- load_prompts(prompts_path)
  if (!is.null(code)) {
    if (is.null(error)) stop("Give the compiler's `error` with the `code` to fix.", call. = FALSE)
    user <- paste0(prompts$refine$long, "\n\n<model_code>\n", paste(code, collapse = "\n"), "\n</model_code>\n\n",
                   "<error_message>\n", paste(error, collapse = "\n"), "\n</error_message>")
    return(structure(list(system = prompts$refine$system, user = user, task = "refine"), class = "mvp_prompt"))
  }
  if (!is.null(attachment)) {
    user <- paste0(prompts$translate$long, "\n\n", attachment_task(attachment))
    return(structure(list(system = prompts$translate$system, user = user, task = "translate"), class = "mvp_prompt"))
  }
  if (!is.null(text)) {
    user <- paste0(prompts$translate$long, "\n\n<model_file name=\"model description\">\n", paste(text, collapse = "\n"),
                   "\n</model_file>")
    return(structure(list(system = prompts$translate$system, user = user, task = "translate"), class = "mvp_prompt"))
  }
  if (is.null(file)) stop("Give the model `file`, `text` or `attachment` to translate (or `code` and `error` to fix).", call. = FALSE)
  m <- read_model_file(file)
  if (m$kind == "mrgsolve") stop(basename(file), " is already mrgsolve code: load it with mvp_model(file = ...).", call. = FALSE)
  user <- paste0(prompts$translate$long, "\n\n<model_file name=\"", basename(file), "\">\n", m$text, "\n</model_file>")
  if (m$kind == "nonmem") {
    ext <- find_ext_file(file, ext_file)
    if (!is.null(ext)) {
      est <- mvp_nonmem_estimates(ext)
      user <- paste0(user, "\n\n<final_estimates file=\"", basename(ext), "\">\n",
                     paste(utils::capture.output(print(est, row.names = FALSE)), collapse = "\n"),
                     "\n</final_estimates>\nUse these final estimates (not the initial estimates in $THETA, $OMEGA ",
                     "and $SIGMA) as the parameter values and variances of the mrgsolve model.")
    }
  }
  structure(list(system = prompts$translate$system, user = user, task = "translate"), class = "mvp_prompt")
}

#' @export
print.mvp_prompt <- function(x, ...) {
  cat("<mvp_prompt>", if (identical(x$task, "refine")) "fix code that did not compile" else "translate to mrgsolve", "\n")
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
#'   key set up as for 'ellmer').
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
#' @seealso [mvp_model()], [mvp_translation_prompt()], [mvp_translate_nonmem()]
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
      say("Compiled", if (attempt > 0) paste0(" after ", attempt, " fix(es)"), ". Check the translation: mvp_params() and mrgsolve::see().")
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
