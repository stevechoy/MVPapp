# Scripting interface (mvp_*): same numbers as the app's helpers

api_model <- local({
  mod <- NULL
  function() {
    if (is.null(mod)) mod <<- mvp_model("1cmt")
    mod
  }
})

test_that("mvp_templates() lists the app's templates with ids", {
  tm <- mvp_templates()
  expect_s3_class(tm, "data.frame")
  expect_named(tm, c("id", "name", "description"))
  expect_true(all(c("1cmt", "2cmt", "2cmt_abs", "blank") %in% tm$id))
  expect_true(all(tm$name %in% model_examples_list))
  expect_false(anyNA(tm$description))
  expect_error(mvp_model("nope"), "Unknown template")
  expect_error(mvp_model(), "exactly one")
  expect_error(mvp_model("1cmt", code = "x"), "exactly one")
})

test_that("every template compiles", {
  skip_on_cran() # compiles all templates
  for (id in mvp_templates()$id) {
    mod <- mvp_model(id)
    expect_true(mrgsolve::is.mrgmod(mod), info = id)
  }
})

test_that("mvp_model() sets parameters and mvp_params() describes the model", {
  skip_on_cran() # compiles an mrgsolve model
  mod <- mvp_model("2cmt", params = list(CL = 3, VC = 10))
  p <- mvp_params(mod)
  expect_s3_class(p, "mvp_params")
  expect_equal(p$parameters$value[p$parameters$name == "CL"], 3)
  expect_equal(p$parameters$value[p$parameters$name == "VC"], 10)
  expect_equal(p$parameters$description[p$parameters$name == "VC"], "Central volume")
  expect_equal(p$compartments$name, c("CENT", "PERI"))
  expect_true(all(c("CP", "CT", "CENT") %in% p$outputs))
  expect_equal(dimnames(p$omega)[[1]], c("ECL", "EVC", "EVP", "EQ"))
  expect_output(print(p), "Parameters")
  expect_error(mvp_model("2cmt", params = list(V2 = 10)), "Unknown parameter.*VC")
  expect_error(mvp_model("2cmt", params = list(CL = "a")), "single finite numbers")
  expect_error(utils::capture.output(suppressMessages(mvp_model(code = "$PARAM CL = 1\n$CMT A\n$ODE dxdt_A = not_defined;"))),
               "did not compile")
})

test_that("mvp_dose() and mvp_times() build the app's inputs", {
  d <- c(mvp_dose(100), mvp_dose(50, ii = 168, n = 12, start = 168))
  expect_s3_class(d, "mvp_dose")
  expect_equal(nrow(d), 2)
  expect_equal(d$n, c(1, 12))
  expect_error(mvp_dose(10, n = 3), "ii")
  expect_error(mvp_dose(-1), "amt")
  expect_error(mvp_dose(10, n = 1.5), "whole")
  expect_equal(mvp_times(4, 1), c(0, 1, 2, 3, 4))
  expect_equal(mvp_times(4, 2, add_zero = FALSE), c(2, 4))
  expect_equal(mvp_times(times = c(3, 1, 1)), c(0, 1, 3))
  expect_error(mvp_times(4, 5), "every")
})

test_that("mvp_population() samples a database without changing the session's random state", {
  set.seed(1); before <- .Random.seed
  pop <- mvp_population(40, db = "NHANES", age = c(6, 12), seed = 3)
  expect_identical(.Random.seed, before)
  expect_equal(nrow(pop), 40)
  expect_equal(pop$ID, 1:40)
  expect_true(all(pop$AGEMO >= 72 & pop$AGEMO <= 144))
  expect_true(all(c("SEX", "AGE", "WT", "HT", "BMI", "BSA") %in% names(pop)))
  expect_identical(pop, mvp_population(40, db = "nhanes", age = c(6, 12), seed = 3))
  expect_named(mvp_population(5), "ID")
  expect_error(mvp_population(5, db = "XYZ"), "db")
  expect_error(mvp_population(5, db = "NHANES", age = c(0, 5)), "covers ages")
  # the same sampling as the app's Variability page
  expect_equal(pop, as.data.frame(MVPapp:::sample_age_wt("NHANES", 40, 72, 144, seed.number = 3)),
               ignore_attr = "mvp_population")
})

test_that("mvp_simulate() gives the app's typical-subject simulation", {
  skip_on_cran() # compiles an mrgsolve model
  mod <- api_model()
  dose <- c(mvp_dose(100), mvp_dose(50, ii = 24, n = 3, start = 24))
  sim <- mvp_simulate(mod, dose = dose, times = mvp_times(96, 2), time_unit = "days")
  expect_s3_class(sim, "mvp_sim")
  expect_equal(sim$type, "typical")
  expect_output(print(sim), "Typical subject")
  # what was simulated, to check against the request (as the MCP tools report it)
  expect_output(print(sim), "Dosing used.*Parameters used")
  # as the app: generate_dosing_regimens() + run_single_sim()
  ev <- MVPapp:::generate_dosing_regimens(list(
    list(amt = 100, delay_time = 0, cmt = "CENT", tinf = 0, total = 1, ii = 0),
    list(amt = 50, delay_time = 24, cmt = "CENT", tinf = 0, total = 3, ii = 24)))
  app <- MVPapp:::run_single_sim(mod, ev_df = ev, sampling_times = mvp_times(96, 2), divide_by = 24)
  expect_equal(as.data.frame(sim)$DV, app$DV)
  expect_equal(sim$data$TIMEADJ, sim$data$TIME / 24)
  expect_true(all(sim$data$evid == 0))
  # parameters, compartments by number, and errors
  sim2 <- mvp_simulate(mod, dose = mvp_dose(100, cmt = 1), times = mvp_times(24), params = list(CL = 4))
  sim3 <- mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(24))
  expect_true(all(sim2$data$DV[-1] < sim3$data$DV[-1]))
  expect_error(mvp_simulate(mod, dose = mvp_dose(1, cmt = "GUT")), "Unknown compartment.*CENT")
  expect_error(mvp_simulate(mod, dose = mvp_dose(1, cmt = 5)), "does not exist")
  expect_error(mvp_simulate("not a model"), "Unknown template")
})

test_that("mvp_simulate() with a population matches the app's variability simulation", {
  skip_on_cran() # compiles an mrgsolve model
  mod <- api_model()
  pop <- mvp_population(20, db = "NHANES", age = c(30, 40), seed = 2)
  set.seed(5); before <- .Random.seed
  sim <- mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(24, 4), population = pop, seed = 11)
  expect_identical(.Random.seed, before)
  expect_equal(sim$type, "population")
  expect_equal(length(unique(sim$data$ID)), 20)
  expect_true(all(c("WT", "AGE") %in% names(sim$data)))
  app <- MVPapp:::run_single_sim(mod, ev_df = MVPapp:::generate_dosing_regimens(list(
    list(amt = 100, delay_time = 0, cmt = "CENT", tinf = 0, total = 1, ii = 0))),
    sampling_times = mvp_times(24, 4), ext_db = pop, seed = 11)
  expect_equal(sim$data$DV, app$DV)
  # reproducible, and a number of subjects works without a database
  expect_equal(mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(24, 4), population = pop, seed = 11)$data$DV,
               sim$data$DV)
  expect_equal(length(unique(mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(4), population = 7)$data$ID)), 7)
  # OMEGA changes
  sim_om <- mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(4), population = 5, omega = c(ECL = 0.3))
  expect_equal(unname(mvp_params(sim_om$model)$omega["ECL", "ECL"]), 0.3)
  expect_error(mvp_simulate(mod, population = 5, omega = c(BAD = 0.1)), "Unknown OMEGA")
  expect_error(suppressMessages(mvp_simulate(mod, population = 5, omega = c(ECL = -1))), "not valid")
  # exposures
  ex <- mvp_exposures(sim, "DV")
  expect_equal(nrow(ex), 20)
  expect_true(all(c("Cmax", "AUC", "Cavg", "Tmax") %in% names(ex)))
  sm <- mvp_exposures(sim, "DV", summarise = TRUE)
  expect_equal(sm$metric, c("Cmin", "Cmax", "Cavg", "Clast", "AUC", "Tmax", "Tmin"))
  expect_equal(sm$median[sm$metric == "AUC"], stats::median(ex$AUC))
  expect_error(mvp_exposures(sim, "NOPE"), "not in the simulated data")
})

test_that("mvp_sensitivity() and mvp_batch() run the app's sensitivity analyses", {
  skip_on_cran() # compiles an mrgsolve model
  mod  <- api_model()
  dose <- mvp_dose(100, ii = 24, n = 3)
  s <- mvp_sensitivity(mod, "CL", values = c(1, 2, 4), dose = dose, times = mvp_times(72))
  expect_equal(s$type, "sensitivity")
  expect_equal(sort(unique(s$data$.value)), c(1, 2, 4))
  ex <- mvp_exposures(s, "DV")
  expect_equal(ex$.value, c(1, 2, 4))
  expect_true(all(diff(ex$AUC) < 0)) # higher clearance, lower AUC
  expect_error(mvp_sensitivity(mod, "XX", 1), "one of the model's parameters")

  b <- mvp_batch(mod, dose = dose, times = mvp_times(72), exclude = c("WTCL", "WTV"), gradient = FALSE)
  expect_equal(b$type, "batch")
  expect_equal(b$batch_table$Name, c("CL", "V", "WT"))
  expect_equal(b$batch_table$Lower, b$batch_table$Reference * 0.5)
  expect_equal(sort(unique(b$data$.cat)), c("Lower", "Reference", "Upper"))
  expect_equal(length(unique(b$data$ID)), 1 + 2 * 3)
  # the default, as the app's checkbox: three values between the reference and each bound
  bg <- mvp_batch(mod, dose = dose, times = mvp_times(72), include = "CL",
                  ranges = data.frame(Name = "CL", Lower = 1, Upper = 5))
  expect_true(bg$settings$gradient)
  expect_equal(length(unique(bg$data$ID)), 1 + 8)
  runs <- unique(bg$data[bg$data$.cat != "Reference", ".value"])
  expect_equal(sort(runs), c(1, 1.25, 1.5, 1.75, 2.75, 3.5, 4.25, 5)) # CL reference 2, bounds 1 and 5
  expect_equal(bg$batch_table$Upper, 5)
  expect_error(mvp_batch(mod, include = "XX"), "Unknown parameter")
})

test_that("mvp_plot() draws each kind of simulation", {
  skip_on_cran() # compiles an mrgsolve model
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  mod  <- api_model()
  dose <- mvp_dose(100, ii = 24, n = 3)
  tt   <- mvp_times(72)
  sim  <- mvp_simulate(mod, dose = dose, times = tt)
  pop  <- mvp_simulate(mod, dose = dose, times = tt, population = 10)
  s3   <- mvp_sensitivity(mod, "CL", c(1, 2, 4), dose = dose, times = tt)
  s5   <- mvp_sensitivity(mod, "CL", c(1, 1.5, 2, 3, 4), dose = dose, times = tt)
  b    <- mvp_batch(mod, dose = dose, times = tt, include = c("CL", "V"))
  obs  <- data.frame(ID = 1, TIME = c(1, 12, 24), DV = c(4, 2, 1))
  plots <- list(mvp_plot(sim), mvp_plot(sim, observed = obs, log_y = TRUE), mvp_plot(pop, interval = c(0.05, 0.95), mean = TRUE),
                mvp_plot(pop, individuals = TRUE), mvp_plot(s3, window = c(48, 72)), mvp_plot(s5),
                mvp_plot(b, type = "tornado", metric = "AUC"), mvp_plot(b, type = "spider", metric = "Cmax", display = "Ratio"))
  for (p in plots) {
    expect_s3_class(p, "ggplot")
    expect_no_error(suppressWarnings(ggplot2::ggplot_build(p))) # log axes warn about the 0 at time 0, as in the app
  }
  expect_equal(plots[[1]]$labels$x, "Time (hours)")
  zoomed <- mvp_plot(pop, window = c(48, 72))
  expect_equal(zoomed$coordinates$limits$x, c(48, 72))
  expect_error(mvp_plot(sim, window = c(72, 48)), "window")
  expect_error(mvp_plot(pop, interval = c(0.9, 0.1)), "interval")
  expect_error(mvp_plot(b, metric = "XX"), "metric")
})

test_that("mvp_bundle() writes the app's reproducible bundle, and only where asked", {
  skip_on_cran() # compiles an mrgsolve model
  mod <- api_model()
  sim <- mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(24, 2), population = 5)
  zip_file <- tempfile(fileext = ".zip")
  expect_identical(mvp_bundle(sim, zip_file), zip_file)
  files <- utils::unzip(zip_file, list = TRUE)$Name
  expect_true(all(c("model.cpp", "simulation.R", "covariate_db.rds") %in% files))
  script <- readLines(unz(zip_file, "simulation.R"))
  expect_true(any(grepl("seq\\(0, tend, by = tdelta\\)", script))) # regular grid written as seq()
  expect_error(mvp_bundle(sim), "file")
  b <- mvp_batch(mod, dose = mvp_dose(1), times = mvp_times(4), include = "CL")
  expect_error(mvp_bundle(b, zip_file), "mvp_simulate")
})

test_that("mvp_data_plot() and mvp_ind_plot() draw the Data Exploration plots", {
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  d <- data.frame(ID = rep(1:5, each = 4), TIME = rep(c(0, 1, 2, 4), 5), DV = c(0, 5, 4, 2) * rep(1:5, each = 4),
                  EVID = rep(c(1, 0, 0, 0), 5), AMT = rep(c(100, 0, 0, 0), 5), GRP = rep(c("A", "B"), length.out = 20))
  p <- suppressMessages(mvp_data_plot(d, "TIME", "DV", color = "GRP", median_line = TRUE, lm = TRUE))
  expect_s3_class(p, "ggplot")
  expect_silent(ggplot2::ggplot_build(p))
  expect_equal(nrow(p$data), 15) # dosing rows left out
  expect_s3_class(suppressMessages(mvp_data_plot(d, "GRP", "DV", boxplot = TRUE)), "ggplot")
  expect_error(mvp_data_plot(d, "TIME", "NOPE"), "NOPE")

  p1 <- suppressMessages(mvp_ind_plot(d, "TIME", "DV", nrow = 1, ncol = 2, dose = "AMT", dose_units = " mg"))
  expect_s3_class(p1, "ggplot")
  expect_equal(sort(unique(p1$data$ID)), 1:2)
  expect_equal(sort(unique(suppressMessages(mvp_ind_plot(d, "TIME", "DV", nrow = 1, ncol = 2, page = 3))$data$ID)), 5)
  expect_equal(sort(unique(suppressMessages(mvp_ind_plot(d, "TIME", "DV", ids = c(2, 4)))$data$ID)), c(2, 4))
  expect_error(mvp_ind_plot(d, "TIME", "DV", nrow = 1, ncol = 2, page = 9), "page")
  dev_before <- grDevices::dev.cur()
  pdf_file <- tempfile(fileext = ".pdf")
  suppressMessages(mvp_ind_plot(d, "TIME", "DV", nrow = 1, ncol = 2, file = pdf_file))
  expect_true(file.exists(pdf_file))
  expect_identical(grDevices::dev.cur(), dev_before)
})

test_that("mvp_nca() runs the app's NCA", {
  skip_if_not_installed("NonCompart")
  skip_if_not_installed("ncar")
  d <- data.frame(ID = rep(1:2, each = 7), TIME = rep(c(0, 0.5, 1, 2, 4, 8, 12), 2),
                  DV = c(0, 4, 6, 5, 3, 1.5, 0.7, 0, 5, 7, 6, 3.5, 1.6, 0.8),
                  EVID = rep(c(1, 0, 0, 0, 0, 0, 0), 2), AMT = rep(c(100, 0, 0, 0, 0, 0, 0), 2))
  res <- mvp_nca(d, dose = "AMT")
  expect_equal(nrow(res), 2)
  expect_equal(res$CMAX, c(6, 7))
  expect_true("AUCLST" %in% names(res))
  expect_equal(mvp_nca(d, dose = 100)$CMAX, res$CMAX)
  report <- tempfile(fileext = ".pdf")
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  dev_before <- grDevices::dev.cur()
  mvp_nca(d, dose = "AMT", report = report)
  expect_true(file.exists(report))
  expect_identical(grDevices::dev.cur(), dev_before)
})
