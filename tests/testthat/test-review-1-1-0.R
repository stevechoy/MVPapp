# Fixes from the pre-CRAN review of the code new in 1.1.0 (#89)

keeps_random_state <- function(f) {
  set.seed(1); a <- stats::runif(1)
  set.seed(1); f(); b <- stats::runif(1)
  identical(a, b)
}

test_that("ZIP entries outside the folder are not extracted (H1)", {
  dir <- tempfile("zipslip"); dir.create(dir)
  src <- file.path(dir, "src"); dir.create(file.path(src, "ok"), recursive = TRUE)
  writeLines("model", file.path(src, "ok", "model.ctl"))
  zipfile <- file.path(dir, "supp.zip")
  zip::zip(zipfile, "ok/model.ctl", root = src)
  target <- file.path(dir, "a", "b")
  expect_equal(MVPapp:::unzip_all(zipfile, target), 0)
  expect_true(file.exists(file.path(target, "ok", "model.ctl")))

  # zip::zip() cannot write unsafe names, so the archive's listing is mocked
  bad <- c("../../evil.txt", "/abs.txt", "C:/win.txt", "a\\..\\..\\win2.txt", "ok/fine.txt", "ok/")
  local_mocked_bindings(zip_list = function(zipfile) data.frame(filename = bad), .package = "zip")
  extracted <- NULL
  local_mocked_bindings(unzip = function(zipfile, files = NULL, exdir = ".") extracted <<- files, .package = "zip")
  expect_equal(MVPapp:::safe_unzip("any.zip", tempfile()), 4)
  expect_equal(extracted, "ok/fine.txt")
})

test_that("paper downloads leave no partial file and use a new folder if needed (L6)", {
  dest <- tempfile()
  local_mocked_bindings(download.file = function(url, destfile, ...) {
    writeLines("partial", destfile)
    stop("timeout")
  }, .package = "utils")
  expect_false(MVPapp:::fetch_url("https://example.org/x.zip", dest))
  expect_false(file.exists(dest))

  dir <- tempfile("papers"); dir.create(dir)
  writeLines("unrelated", file.path(dir, "notes.txt"))
  local_mocked_bindings(fetch_url = function(url, dest, ...) FALSE)
  paper <- suppressWarnings(mvp_fetch_paper("10.1002/psp4.70023", dir = dir))
  expect_equal(normalizePath(dirname(paper$dir)), normalizePath(dir))
  expect_false("notes.txt" %in% paper$files$file)
})

test_that("a `pkg::fun()` call at the top level does not break reading model code (M2)", {
  f <- tempfile(fileext = ".R")
  writeLines(c("library(mrgsolve)", "mrgsolve::mread_cache('x')", "x[[1]](2)",
               "model_code <- \"$PARAM CL = 1\\n$CMT C\""), f)
  expect_equal(MVPapp:::read_model_file(f)$kind, "mrgsolve")
  expect_true(MVPapp:::is_assignment(quote(a <- 1)))
  expect_false(MVPapp:::is_assignment(quote(rxode2::rxode2(mod))))
  expect_false(MVPapp:::is_assignment(quote(f()(1))))
  code <- "mod <- function() { ini({ tcl <- 1 }); model({ cl <- exp(tcl) }) }\nrxode2::rxode2(mod)"
  expect_no_error(MVPapp:::check_translation(code, "rxode2"))
})

test_that("MCP output files never replace earlier ones (M3)", {
  out <- tempfile("mcp-out")
  p1 <- MVPapp:::mcp_output_path(out, NULL, "s1_plot", "png")
  writeLines("x", p1)
  p2 <- MVPapp:::mcp_output_path(out, NULL, "s1_plot", "png")
  writeLines("x", p2)
  expect_equal(basename(c(p1, p2, MVPapp:::mcp_output_path(out, "s1_plot.png", "z", "png"))),
               c("s1_plot.png", "s1_plot-2.png", "s1_plot-3.png"))
})

test_that("mvp_mcp_config() keeps a backup, JSON nulls and quotes in the folder (L2)", {
  skip_if_not_installed("jsonlite")
  f <- tempfile(fileext = ".json")
  writeLines('{"mcpServers": {"other": {"command": "x", "env": {}}}, "sidebar": null}', f)
  utils::capture.output(res <- mvp_mcp_config("C:\\Steve's out", install = TRUE, config_file = f))
  expect_true(file.exists(paste0(f, ".bak")))
  txt <- paste(readLines(f), collapse = "\n")
  expect_match(txt, '"sidebar": null', fixed = TRUE)
  call <- jsonlite::read_json(f)$mcpServers$mvpapp$args[[3]]
  expect_equal(eval(parse(text = sub("MVPapp::mvp_mcp_server", "list", call)))$output_dir, MVPapp:::full_path("C:\\Steve's out"))
  expect_true(jsonlite::validate(res$desktop_json))
})

test_that("MCP populations are capped as in the app (L5)", {
  expect_error(MVPapp:::mcp_population(list(n = 6000)), "At most 5000")
  expect_message(mvp_population(5001), "the app allows up to 5000")
})

test_that("a failed default-model lookup is tried once (L7)", {
  skip_if_not_installed("ellmer")
  rm(list = ls(MVPapp:::llm_default_cache), envir = MVPapp:::llm_default_cache)
  on.exit(rm(list = ls(MVPapp:::llm_default_cache), envir = MVPapp:::llm_default_cache), add = TRUE)
  calls <- 0
  local_mocked_bindings(chat_openai = function(...) { calls <<- calls + 1; stop("no credentials") },
                        .package = "ellmer")
  expect_null(MVPapp:::llm_provider_default("OpenAI"))
  expect_null(MVPapp:::llm_provider_default("OpenAI"))
  expect_equal(calls, 1)
})

test_that("text filters keep quoted values whole (N4)", {
  d <- data.frame(ID = 1:5, ARM = c("A", "B", "B and C", "A", "C"), DOSE = c(10, 20, 30, 40, 50),
                  NOTE = c("x, y", "z", "q", "x, y", "w"))
  expect_equal(MVPapp:::filter_by_text(d, 'ARM == "B and C"')$ID, 3)
  expect_equal(MVPapp:::filter_by_text(d, "ARM in \"B and C\", A & DOSE > 10")$ID, c(3, 4))
  expect_equal(MVPapp:::filter_by_text(d, "NOTE == 'x, y'")$ID, c(1, 4))
  expect_equal(MVPapp:::filter_by_text(d, "DOSE >= 20 and DOSE < 50")$ID, 2:4)
  expect_error(MVPapp:::filter_by_text(d, 'ARM ~ "B and C"'), "Cannot read the filter 'ARM ~ \"B and C\"'")
})

test_that("output paths are checked before writing (N3)", {
  expect_error(MVPapp:::check_file_path(file.path(tempdir(), "x.txt")), "must end in .zip")
  expect_error(MVPapp:::check_file_path(file.path(tempdir(), "no-such-folder", "x.zip")), "does not exist")
  expect_silent(MVPapp:::check_file_path(file.path(tempdir(), "x.rds"), ext = NULL))
})

test_that("the random state is kept, templates compile once, and messages are clear (M1, L4, N1, N2)", {
  skip_on_cran() # compiles an mrgsolve model
  mod <- mvp_model("1cmt")
  expect_identical(mvp_model("1cmt")@package, mod@package)                 # compiled once (L4)
  expect_equal(mrgsolve::param(mvp_model("1cmt", params = list(CL = 3)))$CL, 3)
  expect_equal(mrgsolve::param(mvp_model("1cmt"))$CL, mrgsolve::param(mod)$CL) # the cached model is unchanged
  dose <- mvp_dose(100, ii = 24, n = 2)
  expect_true(keeps_random_state(function() mvp_sensitivity(mod, "CL", c(1, 2), dose = dose)))
  expect_true(keeps_random_state(function() mvp_batch(mod, dose = dose, include = "CL", gradient = FALSE)))
  expect_true(keeps_random_state(function() MVPapp:::free_port()))
  s <- mvp_simulate(mod, dose = dose, times = mvp_times(48))
  expect_error(mvp_exposures(s, start = 500, end = 600), "No sampled times between")
  expect_error(mvp_target(s, 1, var = "NOPE"), "'NOPE' is not in the simulated data")
  expect_error(mvp_save_session(s, file.path(tempdir(), "no-such-folder", "x.rds")), "does not exist")
})
