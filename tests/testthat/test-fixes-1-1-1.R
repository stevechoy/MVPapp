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
