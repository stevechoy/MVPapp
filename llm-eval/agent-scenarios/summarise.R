# Summarise a folder of agent-scenario runs (made by run.sh) into summary.md next to them.
# Usage: Rscript summarise.R <runs folder>
args <- commandArgs(TRUE)
out_dir <- if (length(args)) args[1] else stop("Give the runs folder.")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Needs the jsonlite package.")

read_events <- function(f) {
  lines <- readLines(f, warn = FALSE, encoding = "UTF-8")
  lapply(lines[nzchar(lines)], function(l) tryCatch(jsonlite::fromJSON(l, simplifyVector = FALSE),
                                                   error = function(e) NULL))
}

summarise_run <- function(d) {
  sc <- basename(d)
  f <- file.path(d, "run.jsonl")
  if (!file.exists(f)) return(NULL)
  ev <- Filter(Negate(is.null), read_events(f))
  calls <- list()
  for (e in ev) {
    if (identical(e$type, "assistant")) {
      for (c in e$message$content) if (identical(c$type, "tool_use")) calls[[length(calls) + 1]] <- c
    }
  }
  names_called <- vapply(calls, function(c) c$name, character(1))
  inputs <- vapply(calls, function(c) paste(unlist(c$input), collapse = " "), character(1))
  res <- Filter(function(e) identical(e$type, "result"), ev)
  res <- if (length(res)) res[[length(res)]] else list()
  code <- paste(inputs[names_called %in% c("Bash", "Write", "Edit")], collapse = "\n")
  used_mvpapp <- any(startsWith(names_called, "mcp__mvpapp")) ||
    grepl("library(MVPapp)|MVPapp::|mvp_simulate\\(|mvp_model\\(", code)
  own_code <- grepl("mcode\\(|mread\\(|deSolve|\\$ODE", code) && !grepl("mvp_model\\(", code)
  list(
    scenario = sc,
    outcome = if (isTRUE(res$is_error)) paste("error:", substr(res$result %||% "", 1, 60))
              else res$subtype %||% "no result",
    turns = res$num_turns %||% NA,
    minutes = round((res$duration_ms %||% NA) / 60000, 1),
    cost = round(res$total_cost_usd %||% NA, 2),
    used_mvpapp = used_mvpapp,
    own_code = own_code,
    tools = paste(unique(sub("^mcp__mvpapp__", "", names_called)), collapse = ", "),
    files = paste(list.files(file.path(d, "out"), recursive = TRUE), collapse = ", "),
    prompt = paste(readLines(file.path(d, "prompt.txt"), warn = FALSE, encoding = "UTF-8"), collapse = " "),
    answer = res$result %||% ""
  )
}
`%||%` <- function(x, y) if (is.null(x)) y else x

runs <- Filter(Negate(is.null), lapply(list.dirs(out_dir, recursive = FALSE), summarise_run))
if (!length(runs)) stop("No runs found in ", out_dir)
yn <- function(x) if (isTRUE(x)) "yes" else "no"
md <- c(
  paste0("# Agent scenarios: ", basename(out_dir)), "",
  "Check each answer against the table in this folder's README. \"Own code\" flags model code written",
  "outside MVPapp.", "",
  "| Scenario | Outcome | MVPapp used | Own code | Turns | Minutes | USD | Files |",
  "|---|---|---|---|---|---|---|---|",
  vapply(runs, function(r) sprintf("| %s | %s | %s | %s | %s | %s | %s | %s |", r$scenario, r$outcome,
                                   yn(r$used_mvpapp), yn(r$own_code), r$turns, r$minutes, r$cost,
                                   gsub("\\|", "/", r$files)), character(1)),
  "", paste0("Total cost: ", sum(vapply(runs, function(r) r$cost %||% 0, numeric(1)), na.rm = TRUE), " USD"), ""
)
for (r in runs) {
  md <- c(md, paste0("## ", r$scenario), "", paste0("**Request:** ", r$prompt), "",
          paste0("**Tools:** ", r$tools), "", "**Answer:**", "", r$answer, "")
}
con <- file(file.path(out_dir, "summary.md"), open = "wb")
writeLines(enc2utf8(md), con, useBytes = TRUE)
close(con)
cat(md[seq_len(length(runs) + 8)], sep = "\n")
cat("\nFull answers in", file.path(out_dir, "summary.md"), "\n")
