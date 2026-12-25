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
  expect_message(p <- mvp_ind_plot(text_y, x = "TIME", y = "DV", dose = "AMT"), "not numbers.*\\(BLQ\\)")
  expect_no_error(ggplot2::ggplot_build(p))
  text_y$DV <- rep(c("low", "high"), 4)                 # no numbers at all: nothing to scale the bars to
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

# Review of 2026-12-21 ---------------------------------------------------------

no_wt_model <- function(name) {
  mrgsolve::mcode(name, "$PARAM CL = 5, V = 50\n$CMT CENT\n$PKMODEL ncmt = 1\n$TABLE double CP = CENT/V;\n$CAPTURE CP",
                  quiet = TRUE)
}

test_that("mg/kg doses use the population's weights, and are refused without a weight", {
  skip_on_cran() # compiles a model
  mod  <- no_wt_model("no_wt")
  opts <- mvp_dose_options(weight_based = TRUE)
  pop  <- mvp_population(3, "NHANES")
  sim  <- mvp_simulate(mod, mvp_dose(10), mvp_times(4), population = pop, dose_options = opts)
  expect_equal(as.data.frame(sim$events_post)$amt, 10 * pop$WT)
  expect_output(print(sim), "multiplied by each subject's WT")
  # no weight anywhere: an error that says so, not an unscaled dose
  expect_error(mvp_simulate(mod, mvp_dose(10), mvp_times(4), dose_options = opts), "needs a weight")
  expect_error(mvp_simulate(mod, mvp_dose(10), mvp_times(4), population = 3, dose_options = opts), "needs a weight")
  expect_error(mvp_sensitivity(mod, "CL", 5, mvp_dose(10), mvp_times(4), dose_options = opts), "needs a weight")
  expect_error(mvp_batch(mod, mvp_dose(10), mvp_times(4), dose_options = opts), "needs a weight")
  # in the app: one notification, no simulation
  expect_message(out <- MVPapp:::run_single_sim(mod, ev_df = mrgsolve::ev(amt = 10), wt_based_dosing = TRUE,
                                                sampling_times = 0:4), "\\[ERROR\\] Weight-based dosing needs a weight")
  expect_null(out)
  # the bundle's script gives the same doses
  zip_file <- tempfile(fileext = ".zip")
  dir <- tempfile("bundle"); dir.create(dir)
  on.exit(unlink(c(zip_file, dir), recursive = TRUE), add = TRUE)
  mvp_bundle(sim, zip_file)
  zip::unzip(zip_file, exdir = dir)
  env <- new.env()
  old <- setwd(dir); on.exit(setwd(old), add = TRUE)
  grDevices::pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  utils::capture.output(suppressMessages(source("simulation.R", local = env)))
  expect_equal(env$event_data$amt, 10 * pop$WT)
})

test_that("weight-based and MW-converted infusions given with a rate keep their duration", {
  skip_on_cran()
  mod <- mrgsolve::param(mvp_model("1cmt"), WT = 70)
  ev  <- mrgsolve::ev(amt = 100, rate = 100)
  sim <- mvp_simulate(mod, ev, mvp_times(4), dose_options = mvp_dose_options(weight_based = TRUE))
  post <- as.data.frame(sim$events_post)
  expect_equal(post$amt / post$rate, 1)
  expect_equal(post$amt, 7000)
  # codes for a modelled rate or duration are not scaled
  coded <- MVPapp:::transform_ev_df(mod, mrgsolve::ev(amt = 100, rate = -2), FALSE, FALSE, FALSE,
                                    wt_based_dosing = TRUE)
  expect_equal(as.data.frame(coded)$rate, -2)
  # the bundle's script too, with both conversions
  sim <- mvp_simulate(mod, ev, mvp_times(4),
                      dose_options = mvp_dose_options(weight_based = TRUE, mw = 500, mw_factor = 1000))
  zip_file <- tempfile(fileext = ".zip")
  dir <- tempfile("bundle"); dir.create(dir)
  on.exit(unlink(c(zip_file, dir), recursive = TRUE), add = TRUE)
  mvp_bundle(sim, zip_file)
  zip::unzip(zip_file, exdir = dir)
  env <- new.env()
  old <- setwd(dir); on.exit(setwd(old), add = TRUE)
  grDevices::pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  utils::capture.output(suppressMessages(source("simulation.R", local = env)))
  expect_equal(env$event_data$amt, 14000)
  expect_equal(env$event_data$rate, 14000)
  obs <- env$solved_output[env$solved_output$evid == 0, ]
  expect_equal(obs$CENT, sim$data$CENT)
})

nonmem_style <- function() {
  data.frame(ID = rep(1:3, each = 4), TIME = rep(c(0, 1, 2, 8), 3), EVID = rep(c(1, 0, 0, 0), 3),
             AMT = rep(c("100", ".", ".", "."), 3), CMT = 1,
             DV = c(".", "1.9", "1.5", "0.8", ".", "12.5", "1.5", "0.8", ".", "1.9", "100.1", "0.8"))
}

test_that("observed data with '.' for missing DV are plotted at their values", {
  skip_on_cran()
  f <- tempfile(fileext = ".csv")
  on.exit(unlink(f), add = TRUE)
  utils::write.csv(nonmem_style(), f, row.names = FALSE, quote = FALSE)
  expect_no_message(d <- mvp_data(f))
  expect_type(d$DV, "double")
  expect_equal(sum(is.na(d$DV)), 3)
  expect_equal(nrow(mvp_data(f, DV > 10)), 2)      # filters compare numbers
  sim <- mvp_simulate("1cmt", mvp_dose(100), mvp_times(24))
  true_dv <- c(1.9, 1.5, 0.8, 12.5, 1.5, 0.8, 1.9, 100.1, 0.8)
  heights <- function(p) {
    layers <- suppressWarnings(ggplot2::ggplot_build(p))$data   # log axis: the model's 0 at time 0
    layers[[which(vapply(layers, nrow, 0L) == 9)[1]]]$y
  }
  for (obs in list(f, nonmem_style(), mvp_observed(f))) {
    expect_equal(sort(as.numeric(heights(mvp_plot(sim, observed = obs)))), sort(true_dv))
  }
  expect_equal(sort(heights(mvp_plot(sim, observed = f, log_y = TRUE))), sort(log10(true_dv)))
  expect_equal(sort(as.numeric(heights(mvp_compare(sim, sim2 = sim, observed = f)))), sort(true_dv))
})

test_that("text that is not a number is reported, and columns without numbers are kept", {
  d <- nonmem_style()
  d$DV[2] <- "<0.1"
  expect_message(out <- mvp_data(d), "DV: values that are not numbers are treated as missing \\(<0.1\\)")
  expect_true(is.na(out$DV[2]))
  d$DV <- rep(c("yes", "no"), 6)
  expect_no_message(out <- mvp_data(d))
  expect_type(out$DV, "character")
  expect_error(mvp_observed(d), "DV must be numbers")
})

test_that("NCA reads concentrations and doses with '.' for missing values", {
  skip_if_not_installed("ncar")
  skip_if_not_installed("NonCompart")
  res <- mvp_nca(nonmem_style())
  expect_equal(res$CMAX, c(1.9, 12.5, 100.1))
  expect_equal(res$CMAXD, res$CMAX / 100)          # the dose was read too
})

test_that("covariates cannot have the names of dosing items", {
  uni <- mvp_covariate("uniform", min = 1, max = 2)
  for (nm in c("ADDL", "time", "Rate", "CMT")) {
    expect_error(mvp_population(3, covariates = stats::setNames(list(uni), nm)), "reads these names as dosing")
  }
  expect_error(MVPapp:::as_population(data.frame(ID = 1:2, SS = 1)), "reads these names as dosing")
  expect_no_error(mvp_population(3, covariates = list(CRCL = uni)))
  # the app renames them
  app_name <- function(x) {
    out <- NULL
    shiny::testServer(function(input, output, session) {}, out <<- MVPapp:::check_cov_name(x, "COV1"))
    out
  }
  expect_equal(vapply(c("ADDL", "addl", "WT", "CRCL"), app_name, "", USE.NAMES = FALSE),
               c("COV1", "COV1", "COV1", "CRCL"))
})

test_that("printed settings do not show a model parameter that each subject's covariate replaces", {
  skip_on_cran()
  mod <- mvp_model("1cmt")
  sim <- mvp_simulate(mod, mvp_dose(100), mvp_times(4), population = mvp_population(3, "NHANES"))
  expect_output(print(sim), "WT = each subject's own")
  expect_output(print(sim), "CL = [0-9]")
  per_kg <- mvp_simulate(mod, mvp_dose(1), mvp_times(4), dose_options = mvp_dose_options(weight_based = TRUE))
  expect_output(print(per_kg), "multiplied by WT = 70\\).*WT = 70")
})

test_that("mvp_mcp_config() handles new, empty and broken settings files, and keeps every backup", {
  skip_if_not_installed("jsonlite")
  root <- gsub("\\\\", "/", tempfile("cfg"))
  old_env <- Sys.getenv(c("LOCALAPPDATA", "APPDATA"), unset = NA)
  on.exit({
    for (n in names(old_env)) if (is.na(old_env[[n]])) Sys.unsetenv(n) else do.call(Sys.setenv, as.list(old_env[n]))
    unlink(root, recursive = TRUE)
  }, add = TRUE)
  Sys.setenv(LOCALAPPDATA = file.path(root, "Local"), APPDATA = file.path(root, "Roaming"))
  # the newer folder exists, but Claude Desktop has not written its file yet
  dir.create(file.path(root, "Local", "Claude-Data", "claude_x"), recursive = TRUE)
  expect_identical(MVPapp:::claude_desktop_config_path("Windows"),
                   file.path(root, "Local", "Claude-Data", "claude_x", "claude_desktop_config.json"))
  # ... but a file in the other place goes before an empty folder
  store <- file.path(root, "Local", "Packages", "Claude_1", "LocalCache", "Roaming", "Claude")
  dir.create(store, recursive = TRUE)
  file.create(file.path(store, "claude_desktop_config.json"))
  expect_identical(MVPapp:::claude_desktop_config_path("Windows"), file.path(store, "claude_desktop_config.json"))

  f <- file.path(root, "settings.json")
  install <- function() utils::capture.output(mvp_mcp_config("/tmp/out", install = TRUE, config_file = f))
  file.create(f)
  install()
  expect_named(jsonlite::read_json(f)$mcpServers, "mvpapp")
  writeLines("{ broken", f)
  expect_error(install(), "not valid JSON, so nothing was changed")
  expect_identical(readLines(f), "{ broken")
  # the user's original stays in a backup however often this is run
  unlink(list.files(root, pattern = "[.]bak", full.names = TRUE))
  writeLines('{"mine": 1}', f)
  install(); install(); install()
  expect_identical(readLines(paste0(f, ".bak")), '{"mine": 1}')
  expect_true(all(file.exists(paste0(f, c(".bak2", ".bak3")))))
})

test_that("missing simulated values give a warning with the exposure metrics", {
  # AUC of a constant 1 over [0, 4] is 4; the NA at time 2 leaves out the two intervals next to it
  d <- data.frame(ID = 1, USUBJID = "1", TIME = 0:4, evid = 0, CP = c(1, 1, NA, 1, 1))
  expect_warning(ex <- MVPapp:::exposures_table(d, "CP", -Inf, Inf), "1 of 5 simulated values of CP are missing")
  expect_equal(ex$AUC, 2)
  expect_warning(MVPapp:::pknca_table(d, "CP", 0, 4), "AUC and Cavg leave out the intervals")
  expect_no_warning(MVPapp:::exposures_table(d, "CP", 3, 4))   # none missing in this window
  d$CP[3] <- 1
  expect_no_warning(ex <- MVPapp:::exposures_table(d, "CP", -Inf, Inf))
  expect_equal(ex$AUC, 4)
})

test_that("the MCP tools pass the warnings of exposure metrics on", {
  skip_on_cran() # compiles a model
  skip_if_not_installed("ellmer")
  skip_if_not_installed("mcptools")
  tools <- mvp_mcp_tools(output_dir = tempfile("mcp-out"))
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  code <- paste0("$PARAM CL = 5, V = 50\n$CMT CENT\n$PKMODEL ncmt = 1\n",
                 "$TABLE double CP = CENT/V; if(TIME > 9 && TIME < 12) CP = sqrt(-1.0);\n$CAPTURE CP")
  tools$mvp_load_model(code = code)
  out <- tools$mvp_simulate(model_id = "m1", doses = list(amt = 100), end = 24, every = 1)
  expect_match(out, "Warning (tell the user): 2 of 25 simulated values of CP are missing", fixed = TRUE)
  expect_match(tools$mvp_exposures(result_id = "s1"), "2 of 25 simulated values", fixed = TRUE)
  expect_match(tools$mvp_exposures(result_id = "s1", start = 0.5, end = 8), "start of the time window", fixed = TRUE)
  expect_no_match(tools$mvp_exposures(result_id = "s1", start = 0, end = 8), "Warning")
  expect_match(tools$mvp_compare(result_ids = list("s1", "s1"), names = list("a", "b"), type = "table"),
               "2 of 25 simulated values", fixed = TRUE)
  expect_match(tools$mvp_target(result_ids = list("s1"), target = 1, metric = "AUC"), "2 of 25", fixed = TRUE)
})

test_that("mvp_target() accepts only exposure metrics", {
  skip_on_cran()
  sim <- mvp_simulate("1cmt", mvp_dose(100), mvp_times(24))
  for (bad in list("ID", "USUBJID", ".varname", "auc", c("AUC", "Cmax"), 1)) {
    expect_error(mvp_target(sim, target = 1, metric = bad), "`metric` must be one of AUC, Cmax")
  }
  expect_equal(mvp_target(sim, target = 0, metric = "AUC")$n_above, 1)
  expect_error(mvp_compare(sim, sim, type = "exposure", metric = "ID"), "`metric` must be one of")
})

test_that("an MCP population with one age limit uses the database's own limit for the other", {
  pop <- function(...) MVPapp:::mcp_population(list(n = 40, ...))
  expect_true(all(pop(db = "NHANES", age_min = 65)$AGE >= 65))
  expect_equal(attr(pop(db = "NHANES", age_min = 65), "mvp_population")$age, c(65, 85))
  expect_equal(attr(pop(db = "NHANES", age_max = 12), "mvp_population")$age, c(2, 12))
  expect_equal(attr(pop(db = "NHANES"), "mvp_population")$age, c(18, 65))    # the default is unchanged
  expect_no_error(pop(db = "CDC", age_min = 6))
  expect_no_error(pop(db = "WHO", age_max = 2))
  expect_no_error(pop(age_min = 65))                                         # no database: ages are not used
  expect_error(pop(db = "NHANES", age_min = 65, age_max = 100), "covers ages")
})

test_that("bioRxiv, medRxiv and Europe PMC links are recognised", {
  id <- function(x) unlist(MVPapp:::parse_paper_source(x), use.names = FALSE)
  doi <- c("doi", "10.1101/2023.05.01.538912")
  for (end in c("v1", "v2.full", "v1.full.pdf", "v12.abstract", "v1.full-text", "v1.supplementary-material",
                "v1?rss=1", "")) {
    expect_equal(id(paste0("https://www.biorxiv.org/content/10.1101/2023.05.01.538912", end)), doi)
  }
  expect_equal(id("https://www.medrxiv.org/content/10.64898/2026.01.02.26343210v1.full"),
               c("doi", "10.64898/2026.01.02.26343210"))
  expect_equal(id("10.1101/gr.123456.111"), c("doi", "10.1101/gr.123456.111"))   # a journal with the same prefix
  expect_equal(id("https://europepmc.org/article/MED/38123456"), c("pmid", "38123456"))
  expect_equal(id("https://europepmc.org/abstract/med/38123456"), c("pmid", "38123456"))
  expect_equal(id("https://europepmc.org/article/PMC/PMC7654321"), c("pmcid", "PMC7654321"))
})

test_that("two bundles in one R session do not share a build folder", {
  skip_on_cran() # compiles two models
  # Every bundle's model is called "model", and mrgsolve compiles into soloc/<model name>/, where
  # make decides by timestamp: two bundles built in the same session could reuse each other's
  # compiled model, giving the right doses with another model's equations (seen on macOS CI).
  run_bundle <- function(sim) {
    zip_file <- tempfile(fileext = ".zip")
    dir <- tempfile("bundle"); dir.create(dir)
    mvp_bundle(sim, zip_file)
    zip::unzip(zip_file, exdir = dir)
    env <- new.env()
    old <- setwd(dir); on.exit(setwd(old), add = TRUE)
    grDevices::pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
    utils::capture.output(suppressMessages(source("simulation.R", local = env)))
    env$script_build <- grep("^build_folder", readLines("simulation.R"), value = TRUE)
    env
  }
  s1 <- mvp_simulate(no_wt_model("two_a"), mvp_dose(100), mvp_times(4))
  s2 <- mvp_simulate(mrgsolve::param(mvp_model("1cmt"), CL = 9), mvp_dose(100), mvp_times(4))
  e1 <- run_bundle(s1)
  e2 <- run_bundle(s2)
  expect_match(e1$script_build, "mvp-model-[0-9a-f]{8}")
  expect_false(identical(e1$script_build, e2$script_build))   # a build folder of each model's own
  expect_equal(e1$solved_output$CENT[e1$solved_output$evid == 0], s1$data$CENT)
  expect_equal(e2$solved_output$CENT[e2$solved_output$evid == 0], s2$data$CENT)
})
