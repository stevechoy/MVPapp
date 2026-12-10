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
