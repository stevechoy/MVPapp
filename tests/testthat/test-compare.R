# Comparing simulations, target attainment, covariate distributions, app sessions

test_that("custom covariates are drawn as in the app", {
  pop <- mvp_population(50, db = "NHANES", seed = 11,
                        covariates = list(CRCL = mvp_covariate("normal", mean = 110, sd = 20),
                                          ALB  = mvp_covariate("lognormal", gmean = 40, gsd = 1.1),
                                          EGFR = mvp_covariate("uniform", min = 30, max = 60),
                                          JAP  = mvp_covariate("binary", percent = 30, values = c(1, 0))))
  # the app: set.seed(seed + 10000 * i), rounded to 2 decimals
  expect_equal(pop$CRCL, local({ set.seed(11 + 10000); round(rnorm(50, 110, 20), 2) }))
  expect_equal(pop$ALB,  local({ set.seed(11 + 20000); round(rlnorm(50, log(40), log(1.1)), 2) }))
  expect_equal(pop$EGFR, local({ set.seed(11 + 30000); round(runif(50, 30, 60), 2) }))
  expect_equal(sum(pop$JAP == 1), 15)
  expect_true(all(c("WT", "AGE") %in% names(pop)))
  expect_s3_class(attr(pop, "mvp_population")$covariates$CRCL, "mvp_covariate")
  expect_output(print(mvp_covariate("binary", percent = 30)), "30%")
  expect_error(mvp_covariate("normal", mean = 1), "sd")
  expect_error(mvp_covariate("lognormal", gmean = 1, gsd = 0.5), "gsd")
  expect_error(mvp_population(5, covariates = list(WT = mvp_covariate("normal", mean = 70, sd = 10))), "reserved")
  expect_error(mvp_population(5, covariates = list(mvp_covariate("normal", mean = 70, sd = 10))), "named list")
})

test_that("covariates can be sampled from a dataset's subjects", {
  d <- data.frame(ID = rep(1:4, each = 3), CRCL = rep(c(60, 80, 100, 120), each = 3), WT = rep(c(50, 60, 70, 80), each = 3))
  same_n <- mvp_population(4, data = d, data_columns = c("CRCL", "WT"), seed = 2)
  expect_setequal(same_n$CRCL, c(60, 80, 100, 120)) # without replacement when n matches
  more <- suppressMessages(mvp_population(10, db = "NHANES", data = d, data_columns = "WT", seed = 2))
  expect_true(all(more$WT %in% c(50, 60, 70, 80)))     # replaces the database's WT
  expect_error(mvp_population(4, data = d, data_columns = "NOPE"), "NOPE")
})

compare_fixture <- local({
  sims <- NULL
  function() {
    if (is.null(sims)) {
      mod <- mvp_model("1cmt")
      tt  <- mvp_times(72, 2)
      sims <<- list(low  = mvp_simulate(mod, dose = mvp_dose(50, ii = 24, n = 3), times = tt, population = 20, seed = 3),
                    high = mvp_simulate(mod, dose = mvp_dose(100, ii = 24, n = 3), times = tt, population = 20, seed = 3),
                    typ  = mvp_simulate(mod, dose = mvp_dose(50, ii = 24, n = 3), times = tt))
    }
    sims
  }
})

test_that("mvp_compare() compares simulations like the app's Model 1 and Model 2", {
  skip_on_cran() # compiles an mrgsolve model
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  s <- compare_fixture()
  p <- mvp_compare("50 mg" = s$low, "100 mg" = s$high, target = 1)
  expect_s3_class(p, "ggplot")
  expect_no_error(suppressWarnings(ggplot2::ggplot_build(p)))
  expect_equal(levels(p$layers[[length(p$layers) - 1]]$data$.sim), c("50 mg", "100 mg"))
  expect_s3_class(mvp_compare(s$low, s$typ), "ggplot")       # population and typical subject together
  expect_s3_class(mvp_compare(list(a = s$low, b = s$high, c = s$typ), type = "exposure", metric = "Cmin"), "ggplot")
  tab <- mvp_compare(low = s$low, high = s$high, type = "table", start = 48, end = 72)
  expect_equal(unique(tab$simulation), c("low", "high"))
  auc <- tab$median[tab$metric == "AUC"]
  expect_equal(auc[2] / auc[1], 2, tolerance = 1e-3)         # linear model: double dose, double AUC
  expect_error(mvp_compare(s$low, mvp_sensitivity(mvp_model("1cmt"), "CL", 1)), "mvp_simulate")
  expect_error(mvp_compare(a = s$low, a = s$high), "different name")
})

test_that("mvp_target() gives the app's threshold percentages", {
  skip_on_cran() # compiles an mrgsolve model
  s <- compare_fixture()
  tg <- mvp_target(s$low, target = 1, at = c(24, 48))
  expect_equal(tg$time, c(24, 48))
  expect_equal(tg$percent[1], MVPapp:::pct_above_y_at_x(TRUE, s$low$data, "DV", 1, "TIME", 24))
  expect_named(tg, c("simulation", "output", "time", "target", "n_above", "n", "percent"))
  both <- mvp_target(list(low = s$low, high = s$high), target = 1, at = 72)
  expect_true(both$percent[2] >= both$percent[1])
  below <- mvp_target(s$low, target = 1, at = 72, above = FALSE)
  expect_equal(below$n_below + mvp_target(s$low, 1, at = 72)$n_above, 20) # no values of exactly 1
  m <- mvp_target(s$low, target = 0.5, metric = "Cmin", start = 48, end = 72)
  ex <- mvp_exposures(s$low, start = 48, end = 72)
  expect_equal(m$n_above, sum(ex$Cmin > 0.5))
  expect_error(mvp_target(s$low, 1, at = 23.5), "Nearest sampled: 24")
  expect_error(mvp_target(s$low, 1), "either")
})

test_that("mvp_plot() draws a target line", {
  skip_on_cran() # compiles an mrgsolve model
  p <- mvp_plot(compare_fixture()$low, target = 2)
  expect_true(any(vapply(p$layers, function(l) inherits(l$geom, "GeomHline"), logical(1))))
})

test_that("a simulation becomes an app session (open in app)", {
  skip_on_cran() # compiles an mrgsolve model
  mod <- mvp_model("2cmt_abs", params = list(CL = 3, KA = 1))
  pop <- mvp_population(30, db = "NHANES", age = c(30, 50), seed = 7,
                        covariates = list(CRCL = mvp_covariate("normal", mean = 100, sd = 15)))
  s1 <- mvp_simulate(mod, dose = c(mvp_dose(200), mvp_dose(100, ii = 24, n = 6, start = 24)), times = mvp_times(168, 2),
                     population = pop, seed = 7, time_unit = "days")
  s2 <- mvp_simulate(mod, dose = mvp_dose(150, ii = 24, n = 7), times = mvp_times(168, 2))
  obs <- data.frame(ID = 1, TIME = c(12, 36), DV = c(2, 1))
  f <- tempfile(fileext = ".rds")
  expect_identical(mvp_save_session(s1, f, x2 = s2, observed = obs), f)
  st <- readRDS(f)
  expect_equal(st$version, MVPapp:::mvp_version())
  expect_equal(MVPapp:::app_editor_code(st$model$model_input), paste(mod@code, collapse = "\n")) # the editor holds the model code
  expect_equal(c(st$dosing$amt1, st$dosing$amt2, st$dosing$total2, st$dosing$delay_time2), c(200, 100, 6, 24))
  expect_equal(st$dosing$cmt1_model_1, "ABS")
  expect_equal(st$dosing$amt1_2, 150)
  expect_equal(st$dosing$total1_2, 7)
  expect_equal(st$extras$param_values_model_1$CL, 3)
  expect_equal(c(st$sim$tgrid_max, st$sim$delta, st$sim$time_unit), c("168", "2", "24"))
  expect_equal(st$variability$db_model_1, "NHANES")
  expect_equal(st$variability$age_db_model_1, c(30, 50))
  expect_equal(st$variability$custom_cov_1_dist_model_1, "Normal")
  expect_equal(st$settings$custom_cov_1_sd_model_1, 15)
  expect_equal(st$data$uploaded_data, obs)
  expect_true(st$sim$combine_nmdata)
  # irregular sampling goes to the custom sampling times
  s3 <- mvp_simulate(mod, dose = mvp_dose(1), times = mvp_times(times = c(1, 2, 5)))
  st3 <- readRDS(mvp_save_session(s3, tempfile(fileext = ".rds")))
  expect_true(st3$sim$custom_sampling_time_cb)
  expect_equal(st3$sim$custom_sampling_time_text, "1, 2, 5")
  expect_error(mvp_save_session(mvp_sensitivity(mod, "CL", 1), f), "mvp_simulate")
  # the app accepts a session file at launch
  expect_true("session_file" %in% names(formals(mvp_app)))
  app <- readLines(system.file("shiny", "app.R", package = "MVPapp"))
  expect_true(any(grepl("load_session_file(session_file)", app, fixed = TRUE)))
  expect_true(any(grepl("suspendWhenHidden = FALSE", app, fixed = TRUE)))
})

test_that("a comparison gets one reproducible bundle that redraws it", {
  skip_on_cran() # compiles mrgsolve models
  mod <- mvp_model("1cmt_abs")
  pop <- mvp_population(30, db = "NHANES", seed = 5)
  qd  <- mvp_simulate(mod, dose = mvp_dose(200, ii = 24, n = 3), times = mvp_times(72, 1), population = pop, seed = 2)
  bid <- mvp_simulate(mod, dose = mvp_dose(100, ii = 12, n = 6), times = mvp_times(72, 1), population = pop, seed = 2)
  zip_file <- tempfile(fileext = ".zip")
  expect_identical(mvp_bundle(list("200 mg QD" = qd, "100 mg BID" = bid), zip_file, start = 48, end = 72,
                              target = 0.5, at = c(48, 72)), zip_file)
  dir <- tempfile(); utils::unzip(zip_file, exdir = dir)
  expect_setequal(list.files(dir), c("1_200_mg_QD", "2_100_mg_BID", "compare.R", "README.txt"))
  for (f in c("1_200_mg_QD", "2_100_mg_BID")) {
    expect_true(all(c("model.cpp", "simulation.R", "covariate_db.rds") %in% list.files(file.path(dir, f))))
  }
  readme <- readLines(file.path(dir, "README.txt"))
  expect_true(any(grepl("200 mg QD: 30 subjects; dosing: 200 x3 every 24", readme, fixed = TRUE)))
  expect_true(any(grepl("Virtual subjects: the same for all", readme, fixed = TRUE)))
  # compare.R, run on its own (only mrgsolve, dplyr, ggplot2), gives MVPapp's numbers
  res <- tempfile(fileext = ".rds")
  code <- sprintf("setwd('%s'); pdf(NULL); suppressMessages(source('compare.R')); saveRDS(list(ex = as.data.frame(exposure_summary), above = as.data.frame(above)), '%s')",
                  gsub("\\\\", "/", dir), gsub("\\\\", "/", res))
  status <- system2(file.path(R.home("bin"), "Rscript"), c("-e", shQuote(code)), stdout = FALSE, stderr = FALSE)
  expect_equal(status, 0)
  out <- readRDS(res)
  tab <- mvp_compare("200 mg QD" = qd, "100 mg BID" = bid, type = "table", start = 48, end = 72)
  for (m in c("AUC", "Cmax", "Cmin", "Cavg")) {
    expect_equal(out$ex[[paste0(m, "_median")]], tab$median[tab$metric == m], tolerance = 1e-3, label = m)
  }
  tg <- mvp_target(list("200 mg QD" = qd, "100 mg BID" = bid), target = 0.5, at = c(48, 72))
  expect_equal(out$above$n_above, tg$n_above)
  # different models: the README says what differs
  bid2 <- mvp_simulate(mvp_model("1cmt_abs", params = list(CL = 4)), dose = mvp_dose(100, ii = 12, n = 6),
                       times = mvp_times(72, 1))
  zip2 <- tempfile(fileext = ".zip")
  mvp_bundle(list(qd, bid2), zip2)
  dir2 <- tempfile(); utils::unzip(zip2, exdir = dir2)
  r2 <- readLines(file.path(dir2, "README.txt"))
  expect_true(any(grepl("Parameters that differ: CL", r2, fixed = TRUE)))
  expect_true(any(grepl("Virtual subjects: differ", r2, fixed = TRUE)))
  expect_true(any(grepl("1_Model_1/", r2, fixed = TRUE)))
  expect_error(mvp_bundle(list(qd), tempfile(fileext = ".zip")), "at least two")
  expect_error(mvp_bundle(list(a = qd, b = bid), tempfile(fileext = ".zip"), var = "NOPE"), "not an output")
})
