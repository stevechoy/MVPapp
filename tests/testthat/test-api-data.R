# Datasets, populations, dose conversion and overlay options (app parity)

raw_dataset <- function() {
  data.frame(`#subjid` = rep(1:6, each = 4), tafd = rep(c(0, 2, 12, 24), 6),
             dv = c(0, 5, 3, 1, 0, 6, 3.5, 1.2, 0, 10, 6, 2, 0, 11, 7, 2.5, 0, 4, 2, 0.5, 0, 12, 8, 3),
             blq = rep(c(1, 0, 0, 0), 6), evid = 0,
             dose = rep(c(50, 50, 100, 100, 50, 100), each = 4),
             wt = rep(c(60, 70, 80, 90, 65, 75), each = 4), check.names = FALSE)
}

test_that("mvp_data() prepares a dataset as the app's Data Input page", {
  f <- tempfile(fileext = ".csv")
  utils::write.csv(raw_dataset(), f, row.names = FALSE)
  d <- suppressMessages(mvp_data(f))
  expect_true(all(c("ID", "TIME", "CMT", "DV_CFB", "DV_CFBPCT") %in% names(d)))  # created, upper case, no "#"
  expect_equal(nrow(d), 18)                                                      # BLQ rows removed
  expect_equal(d$DV_CFB[d$ID == 1], c(0, -2, -4))                                # baseline: first DV per ID and CMT
  expect_equal(nrow(suppressMessages(mvp_data(f, remove_blq = FALSE))), 24)
  expect_equal(nrow(suppressMessages(mvp_data(f, DOSE == 100, TIME > 5))), 6)
  expect_equal(nrow(suppressMessages(mvp_data(f, one_per_subject = TRUE))), 6)
  expect_false("DV_CFB" %in% names(suppressMessages(mvp_data(f, cfb = FALSE))))
  # the same helpers as the app
  app <- readLines(system.file("shiny", "app.R", package = "MVPapp"))
  expect_true(any(grepl("apply_data_options(uploaded_data()", app, fixed = TRUE)))
  expect_true(any(grepl("add_cfb_columns(nonmem_dataset)", app, fixed = TRUE)))
  expect_error(mvp_data("nope.csv"), "not found")
  expect_error(mvp_data(f2 <- tempfile(fileext = ".xls")), "not found")
})

test_that("text filters are parsed, not evaluated", {
  d <- suppressMessages(mvp_data(raw_dataset()))
  expect_equal(nrow(MVPapp:::filter_by_text(d, "dose == 100 & TIME > 5")), 6)
  expect_equal(nrow(MVPapp:::filter_by_text(d, "DOSE in 50, 100; ID != 1")), 15)
  expect_equal(nrow(MVPapp:::filter_by_text(d, "ID not in 1, 2")), 12)
  expect_equal(nrow(MVPapp:::filter_by_text(d, NULL)), 18)
  expect_error(MVPapp:::filter_by_text(d, "system('echo hi')"), "Cannot read the filter")
  expect_error(MVPapp:::filter_by_text(d, "NOPE == 1"), "not in the dataset")
})

test_that("summary statistics and data plots match the app", {
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  d <- suppressMessages(mvp_data(raw_dataset()))
  s <- mvp_data_summary(d, c("WT", "DOSE"))
  expect_equal(s$variable, c("WT", "DOSE"))
  expect_equal(s$Median, c(72.5, 75))           # one row per subject
  expect_type(s$Mean, "double")
  expect_s3_class(mvp_hist_plot(d, c("WT", "DOSE"), binwidth = 10), "ggplot")
  expect_error(mvp_hist_plot(d, "WT", binwidth = 0), "binwidth")
  skip_if_not_installed("GGally")
  expect_s3_class(mvp_corr_plot(d, c("WT", "DOSE")), "ggmatrix")
  expect_s3_class(mvp_corr_plot(d, c("WT", "DV"), color = "DOSE"), "ggmatrix")
  expect_error(mvp_corr_plot(d, "WT"), "at least 2")
})

test_that("population summaries and plots match the Variability page", {
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  pop <- mvp_population(60, db = "NHANES", seed = 3, covariates = list(CRCL = mvp_covariate("normal", mean = 100, sd = 20)))
  s <- mvp_population_summary(pop)
  expect_equal(unique(s$group), c("All (n = 60)", paste0(c("Males", "Females"), " (n = ", table(pop$SEX), ")")))
  expect_true(all(c("AGE (y)", "WT (kg)", "CRCL") %in% s$variable))
  expect_equal(s$Median[s$group == "All (n = 60)" & s$variable == "CRCL"], round(stats::median(pop$CRCL), 1), tolerance = 0.1)
  expect_equal(unique(mvp_population_summary(pop, by_sex = FALSE)$group), "All (n = 60)")
  expect_s3_class(mvp_population_plot(pop), "ggplot")
  expect_s3_class(mvp_population_plot(pop, "CRCL"), "ggplot")
  covs_only <- mvp_population(20, covariates = list(EGFR = mvp_covariate("uniform", min = 30, max = 90)))
  expect_error(mvp_population_plot(covs_only), "database population")
  expect_error(mvp_population_summary(mvp_population(5)), "no covariates")
})

test_that("doses are converted by molecular weight as in the app", {
  skip_on_cran() # compiles an mrgsolve model
  mod <- mvp_model("1cmt")
  a <- mvp_simulate(mod, dose = mvp_dose(100, ii = 24, n = 2), times = mvp_times(48))
  b <- mvp_simulate(mod, dose = mvp_dose(100, ii = 24, n = 2), times = mvp_times(48), dose_options = mvp_dose_options(mw = 500))
  expect_equal(as.data.frame(b$events)$amt, 100 / 500 * 1e6)
  out <- MVPapp:::default_output(a, NULL)
  expect_equal(b$data[[out]], a$data[[out]] * 2000, tolerance = 1e-6)           # linear model
  expect_equal(as.data.frame(mvp_sensitivity(mod, "CL", c(1, 2), dose = mvp_dose(1),
                                               dose_options = mvp_dose_options(mw = 2, mw_factor = 10))$events)$amt, 5)
  expect_error(mvp_dose_options(mw = -1), "molecular weight")
  expect_error(mvp_simulate(mod, dose = mvp_dose(1), dose_options = list(mw = 2)), "mvp_dose_options")
  expect_output(print(mvp_dose_options(weight_based = TRUE, mw = 500)), "per kg \\(WT\\); divided by MW 500")
  # the bundle and the app session get the original doses and the conversion
  st <- readRDS(mvp_save_session(b, tempfile(fileext = ".rds")))
  expect_equal(c(st$dosing$amt1, st$dosing$mw, st$dosing$multi_factor), c(100, 500, 1e6))
  expect_true(st$dosing$mw_checkbox)
  zip <- tempfile(fileext = ".zip"); mvp_bundle(b, zip)
  dir <- tempfile(); utils::unzip(zip, exdir = dir)
  code <- readLines(list.files(dir, "\\.R$", recursive = TRUE, full.names = TRUE)[1])
  expect_true(any(grepl("mw_value        <- 500", code, fixed = TRUE)))
})

test_that("observed data overlay options and the target time line", {
  skip_on_cran() # compiles an mrgsolve model
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  d <- suppressMessages(mvp_data(raw_dataset()))
  d$CMT[d$ID == 6] <- 3
  mod <- mvp_model("1cmt")
  s <- mvp_simulate(mod, dose = mvp_dose(100, ii = 24, n = 2), times = mvp_times(48))
  obs <- mvp_observed(d, cmt = 2, color = "DOSE", median_by = "DOSE")
  expect_true(obs$median)
  expect_output(print(obs), "CMT 2")
  p <- mvp_plot(s, observed = obs, target_time = 24)
  b <- ggplot2::ggplot_build(p)
  obs_layer <- p$layers[[1]]$data
  expect_false(6 %in% obs_layer$ID)                                             # CMT filter
  expect_true(any(vapply(p$layers, function(l) inherits(l$stat, "StatSummary"), logical(1))))
  expect_true(any(vapply(p$layers, function(l) inherits(l$geom, "GeomVline"), logical(1))))
  expect_error(mvp_observed(d, cmt = 9), "no rows with CMT 9")
  expect_error(mvp_observed(d, color = "NOPE"), "NOPE")
  expect_s3_class(mvp_plot(s, observed = d), "ggplot")                         # a data frame is enough
  expect_error(mvp_plot(s, target_time = c(1, 2)), "one time")
  pop <- mvp_simulate(mod, dose = mvp_dose(100), times = mvp_times(24), population = 10)
  expect_warning(mvp_plot(pop, observed = mvp_observed(d, color = "DOSE")), "typical-subject")
  expect_s3_class(mvp_plot(pop, observed = mvp_observed(d, median = TRUE, points = FALSE), target_time = 12), "ggplot")
  expect_s3_class(mvp_compare(s, pop, observed = mvp_observed(d, cmt = 2, median = TRUE), target_time = 12), "ggplot")
  # carried into the app session
  st <- readRDS(mvp_save_session(pop, tempfile(fileext = ".rds"), observed = mvp_observed(d, cmt = 2),
                               target = 1, target_time = 12))
  expect_equal(st$sim$filter_cmt, "2")
  expect_equal(c(st$variability$y_value_threshold, st$variability$x_value_threshold), c("1", "12"))
  expect_true(st$variability$show_x_intercept_threshold)
  expect_error(mvp_save_session(pop, tempfile(), target_time = 12.5), "sampling times")
})

test_that("sampling points can be shown on population plots (sparse custom times)", {
  skip_on_cran() # compiles an mrgsolve model
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  tt <- mvp_times(times = c(0.5, 1, 2, 4, 8, 24, 144.5, 145, 146, 148, 152, 168))
  s <- mvp_simulate(mvp_model("1cmt_abs"), dose = mvp_dose(100, ii = 24, n = 7), times = tt, population = 10)
  has_points <- function(p) any(vapply(p$layers, function(l) inherits(l$geom, "GeomPoint"), logical(1)))
  expect_false(has_points(mvp_plot(s)))
  p <- mvp_plot(s, points = TRUE, window = c(144, 168))
  expect_true(has_points(p))
  pts <- p$layers[[length(p$layers)]]$data
  expect_setequal(pts$TIME, c(0, tt[tt > 0]))   # one point per sampling time, on the median
  expect_no_error(ggplot2::ggplot_build(p))
})
