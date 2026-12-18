test_that("app.R registers the watermark method when MVPapp is not installed (#82)", {
  app <- readLines(system.file("shiny", "app.R", package = "MVPapp"))
  expect_true(any(grepl('registerS3method("drawDetails", "watermark"', app, fixed = TRUE)))
})

test_that("static plots get the watermark when app.R loads MVPapp from source (#82)", {
  skip_on_cran()                                         # sources the whole app
  shiny_dir <- test_path("..", "..", "inst", "shiny")    # the source tree only, as with runGitHub()
  skip_if_not(file.exists(file.path(shiny_dir, "app.R")) &&
                file.exists(file.path(shiny_dir, "..", "..", "DESCRIPTION")), "not run from the source tree")
  rscript <- file.path(R.home("bin"), "Rscript")
  script <- tempfile(fileext = ".R")
  writeLines(c(
    'env <- new.env()',
    'invisible(suppressMessages(sys.source("app.R", envir = env)))',
    'with(env, {',
    '  p <- ggplot2::ggplot(data.frame(x = 1:10, y = 1:10), ggplot2::aes(x, y)) + ggplot2::geom_line()',
    '  f0 <- tempfile(fileext = ".png"); f1 <- tempfile(fileext = ".png")',
    '  png(f0); print(p + add_watermark(FALSE)); invisible(dev.off())',
    '  png(f1); print(p + add_watermark(TRUE)); invisible(dev.off())',
    '  cat(!identical(unname(tools::md5sum(f0)), unname(tools::md5sum(f1))))',
    '})'), script)
  old <- setwd(shiny_dir)
  on.exit(setwd(old), add = TRUE)
  out <- system2(rscript, c("--no-init-file", shQuote(script)), stdout = TRUE, stderr = FALSE)
  expect_equal(utils::tail(out, 1), "TRUE")              # the watermark changed the picture
})

# ---- #44 leftovers -------------------------------------------------------------------------------

test_that("the smoother draws ggplot2's default curve without its console message (#44)", {
  set.seed(2)
  small <- data.frame(ID = rep(1:100, each = 5), TIME = round(runif(500, 0, 24), 2), EVID = 0, CMT = 1)
  small$DV <- 10 * exp(-0.1 * small$TIME) * exp(rnorm(500, 0, 0.2))
  big <- small[rep(seq_len(500), 3), ]
  big$ID <- rep(1:300, each = 5)
  big$TIME <- round(runif(1500, 0, 24), 2)
  for (d in list(small, big)) {                          # loess below 1000 points, a GAM above
    p <- suppressMessages(mvp_data_plot(d, x = "TIME", y = "DV", smoother = TRUE))
    expect_no_message(b <- ggplot2::ggplot_build(p))
    default <- suppressMessages(ggplot2::ggplot_build(
      ggplot2::ggplot(d, ggplot2::aes(TIME, DV)) + ggplot2::stat_smooth(se = FALSE)))
    expect_equal(b$data[[length(b$data)]]$y, default$data[[1]]$y)
  }
})

test_that("individual plots with a text Y or a text dose column neither fail nor warn (#44)", {
  d <- data.frame(ID = rep(1:2, each = 4), TIME = rep(c(0, 1, 4, 24), 2), EVID = rep(c(1, 0, 0, 0), 2), CMT = 1,
                  AMT = rep(c(100, 0, 0, 0), 2), DV = rep(c(0, 8, 5, 1), 2))
  text_y <- d
  text_y$DV <- as.character(text_y$DV)
  text_y$DV[3] <- "BLQ"
  expect_message(p <- mvp_ind_plot(text_y, x = "TIME", y = "DV", dose = "AMT"), "Dose bars are not drawn")
  expect_no_error(ggplot2::ggplot_build(p))
  text_dose <- d
  text_dose$AMT <- as.character(text_dose$AMT)
  text_dose$AMT[2] <- "."
  expect_no_warning(p <- mvp_ind_plot(text_dose, x = "TIME", y = "DV", dose = "AMT"))
  expect_no_warning(ggplot2::ggplot_build(p))
})

test_that("AUC areas in the sensitivity plot take their line's colour when two values are equal (#44)", {
  mk <- function(k) data.frame(TIMEADJ = 0:24, CP = 10 * exp(-k * (0:24)))
  for (v in list(c(1, 2, 2), c(1, 1, 2), c(1, 2, 3))) {
    p <- MVPapp:::plot_three_data_with_nm(mk(0.1 * v[1]), mk(0.1 * v[2]), mk(0.1 * v[3]), param_name = "CL",
                                          param_min_value = v[1], param_mid_value = v[2], param_max_value = v[3],
                                          x_min = 0, x_max = 24, yvar = "CP", geom_ribbon_option = TRUE)
    b <- ggplot2::ggplot_build(p)
    lines <- b$data[[length(b$data)]]
    line_col <- vapply(split(lines$colour, lines$group), unique, "")  # groups: Max, Mid, Min (alphabetical)
    names(line_col) <- c("Max", "Mid", "Min")
    ribbon_fill <- vapply(1:3, function(i) unique(b$data[[i]]$fill), "")
    expect_equal(ribbon_fill, unname(line_col[c("Min", "Mid", "Max")]), info = paste(v, collapse = "/"))
  }
})

test_that("the correlation plot's colour variable is not drawn as an extra panel (#44)", {
  skip_if_not_installed("GGally")
  set.seed(3)
  d <- data.frame(ID = 1:60, WT = rnorm(60, 70, 10), AGE = runif(60, 20, 70), SEX = rep(0:1, 30))
  p <- mvp_corr_plot(d, c("WT", "AGE"), color = "SEX")
  expect_equal(p$xAxisLabels, c("WT", "AGE"))
  expect_equal(mvp_corr_plot(d, c("WT", "AGE", "SEX"), color = "SEX")$xAxisLabels, c("WT", "AGE", "SEX"))
})

# ---- #95: the MCP server's helper session (Windows) ----------------------------------------------

test_that("models compile in the helper session and run here (#95)", {
  skip_on_cran()
  skip_if_not_installed("callr")
  # the server starts the helper only on Windows: start it here to test the same path
  .mvp_state <- MVPapp:::.mvp_state
  .mvp_state$helper <- callr::r_session$new(wait = TRUE)
  on.exit(MVPapp:::helper_stop(), add = TRUE)
  helper_pid <- .mvp_state$helper$get_pid()
  mod <- mvp_model(code = paste0("$PARAM CL = 2, V = 20\n$CMT CENT\n$ODE dxdt_CENT = -CL/V*CENT;\n",
                                 "$TABLE double CP = CENT/V;\n$CAPTURE CP\n"))
  expect_true(mrgsolve::is.mrgmod(mod))
  sim <- mvp_simulate(mod, dose = mvp_dose(100, cmt = 1), times = mvp_times(end = 24, every = 1))
  expect_equal(as.data.frame(sim)$CP[as.data.frame(sim)$TIME == 10][1], 5 * exp(-1), tolerance = 1e-4)
  # a compile error comes back from the helper with its message
  bad <- tryCatch(mvp_model(code = "$PARAM CL = 2\n$CMT CENT\n$ODE dxdt_CENT = -CL * NOPE;\n"),
                  mvp_compile_error = function(e) e)
  expect_s3_class(bad, "mvp_compile_error")
  expect_match(bad$details, "NOPE")
  # the helper did the work, and is still the same session
  expect_equal(.mvp_state$helper$get_pid(), helper_pid)
  expect_identical(MVPapp:::in_helper(function() Sys.getpid()), helper_pid)
})

test_that("with no helper, in_helper() runs the function here (#95)", {
  expect_null(MVPapp:::.mvp_state$helper)
  expect_identical(MVPapp:::in_helper(function(x) x + Sys.getpid(), list(x = 1)), 1 + Sys.getpid())
})

test_that("the MCP server does not present itself as an RStudio console (#95)", {
  old_env <- Sys.getenv(c("RSTUDIO", "RSTUDIO_SESSION_PID"), unset = NA)
  old_opt <- options(cli.width = NULL, cli.num_colors = NULL, cli.hyperlink = NULL, cli.dynamic = NULL)
  on.exit({
    for (n in names(old_env)) if (is.na(old_env[[n]])) Sys.unsetenv(n) else do.call(Sys.setenv, as.list(old_env[n]))
    options(old_opt)
  }, add = TRUE)
  Sys.setenv(RSTUDIO = "1", RSTUDIO_SESSION_PID = "12345")
  MVPapp:::mcp_server_session()
  expect_identical(Sys.getenv("RSTUDIO"), "")
  expect_identical(Sys.getenv("RSTUDIO_SESSION_PID"), "")
  # cli takes the width from this option instead of asking the console (cli is not called directly
  # here: it is not in DESCRIPTION)
  expect_identical(getOption("cli.width"), 80)
  expect_identical(getOption("cli.dynamic"), FALSE)
  # and a warning from a log scale that meets zero is formatted and returned
  w <- tryCatch(ggplot2::ggplot_build(ggplot2::ggplot(data.frame(x = 0:3, y = 0:3), ggplot2::aes(x, y)) +
                                         ggplot2::geom_line() + ggplot2::scale_y_log10()),
                warning = function(w) conditionMessage(w))
  expect_match(w, "infinite", ignore.case = TRUE)
})

test_that("mvp_mcp_config() finds Claude Desktop's settings file in newer Windows installations", {
  root <- gsub("\\\\", "/", tempfile("cfg"))  # forward slashes, as the function returns on Windows
  local <- file.path(root, "Local")
  roaming <- file.path(root, "Roaming")
  old_env <- Sys.getenv(c("LOCALAPPDATA", "APPDATA"), unset = NA)
  on.exit({
    for (n in names(old_env)) if (is.na(old_env[[n]])) Sys.unsetenv(n) else do.call(Sys.setenv, as.list(old_env[n]))
    unlink(root, recursive = TRUE)
  }, add = TRUE)
  Sys.setenv(LOCALAPPDATA = local, APPDATA = roaming)
  find <- function() MVPapp:::claude_desktop_config_path(sys = "Windows")
  touch <- function(path, time) {
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    writeLines("{}", path)
    Sys.setFileTime(path, time)
    path
  }
  # nothing yet: the classic place, to be created
  expect_identical(find(), file.path(roaming, "Claude", "claude_desktop_config.json"))
  touch(file.path(roaming, "Claude", "claude_desktop_config.json"), Sys.time())
  expect_identical(find(), file.path(roaming, "Claude", "claude_desktop_config.json"))
  # a Microsoft Store installation's file comes before it
  store <- touch(file.path(local, "Packages", "AnthropicPBC.Claude_abc", "LocalCache", "Roaming", "Claude",
                           "claude_desktop_config.json"), Sys.time() - 100)
  expect_identical(find(), store)
  # and the newer Claude-Data folder before both; of two account folders, the one changed last
  touch(file.path(local, "Claude-Data", "claude_old", "claude_desktop_config.json"), Sys.time() - 1000)
  new <- touch(file.path(local, "Claude-Data", "claude_new", "claude_desktop_config.json"), Sys.time() - 10)
  expect_identical(find(), new)
  expect_identical(MVPapp:::claude_desktop_config_path(sys = "Linux"), NULL)
})

test_that("the app started in the background is waited for, and its output kept (#95)", {
  # wait_for_app() sees a listening port, and gives up on a closed one
  port <- MVPapp:::free_port()
  srv <- serverSocket(port)
  expect_true(MVPapp:::wait_for_app(port, 2))
  close(srv)
  expect_false(MVPapp:::wait_for_app(port, 1))
  # the last lines of the log, or nothing when it cannot be read
  log <- tempfile(fileext = ".log")
  writeLines(c("Loading required package: shiny", "Error: something failed"), log)
  expect_match(MVPapp:::log_tail(log), "Error: something failed")
  expect_identical(MVPapp:::log_tail(tempfile()), ".")
})

test_that("mvp_open_in_app() starts the app with no input and waits until it answers (#95)", {
  skip_on_cran() # starts an R process with the app
  skip_if_not_installed("shiny")
  calls <- list()
  local_mocked_bindings(in_helper = function(fun, args) { calls <<- c(calls, list(args)); 0L },
                        wait_for_app = function(port, secs) FALSE)
  sim <- structure(list(), class = "mvp_sim")
  local_mocked_bindings(mvp_save_session = function(x, file, ...) invisible(file))
  expect_warning(url <- mvp_open_in_app(sim, background = TRUE), "did not answer at http://127.0.0.1:")
  expect_false(attr(url, "started"))
  expect_identical(calls[[1]]$null_input, if (.Platform$OS.type == "windows") "NUL" else "/dev/null")
  expect_match(calls[[1]]$expr, "^MVPapp::run_mvp\\(session_file = ")
  expect_match(calls[[1]]$log, "mvp_app_.*\\.log$")
})
