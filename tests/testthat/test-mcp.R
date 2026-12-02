# MCP tools (mvp_mcp_tools): argument parsing and tool calls

test_that("named values are read from 'CL = 3, VC = 10' or a named list", {
  expect_equal(MVPapp:::mcp_named_values("CL = 3, VC=10; WT: 70", "params"), list(CL = 3, VC = 10, WT = 70))
  expect_equal(MVPapp:::mcp_named_values(list(CL = 3), "params"), list(CL = 3))
  expect_equal(MVPapp:::mcp_named_values(list("ECL = 1e-1"), "omega"), list(ECL = 0.1))
  expect_null(MVPapp:::mcp_named_values(NULL, "params"))
  expect_null(MVPapp:::mcp_named_values("", "params"))
  expect_error(MVPapp:::mcp_named_values("CL is 3", "params"), "CL = 3, VC = 10")
})

test_that("dosing regimens are read from parallel arrays (as JSON lists or vectors)", {
  # as mcptools passes them: a named list whose arrays are lists
  d <- MVPapp:::mcp_doses(list(amt = list(100, 50), ii = list(0, 168), n = list(1, 12), start = list(0, 168)))
  expect_s3_class(d, "mvp_dose")
  expect_equal(d$amt, c(100, 50))
  expect_equal(d$n, c(1, 12))
  expect_equal(d$start, c(0, 168))
  expect_equal(nrow(MVPapp:::mcp_doses(list(amt = c(10, 20), tinf = 1))), 2) # a single value applies to all
  expect_true(is.na(MVPapp:::mcp_doses(list(amt = 5))$cmt))
  expect_null(MVPapp:::mcp_doses(NULL))
  expect_error(MVPapp:::mcp_doses(list(ii = 24)), "amt")
  expect_error(MVPapp:::mcp_doses(list(amt = c(1, 2, 3), ii = c(1, 2))), "one value per regimen")
})

test_that("population, sampling and file names are read safely", {
  pop <- MVPapp:::mcp_population(list(n = 10, db = "NHANES", age_min = 6, age_max = 12, seed = 1))
  expect_equal(nrow(pop), 10)
  expect_true(all(pop$AGEMO >= 72 & pop$AGEMO <= 144))
  expect_null(MVPapp:::mcp_population(NULL))
  expect_equal(MVPapp:::mcp_times(4, 2, NULL), c(0, 2, 4))
  expect_equal(MVPapp:::mcp_times(NULL, NULL, list(1, 2)), c(0, 1, 2))
  out <- tempfile("mcp-out")
  path <- MVPapp:::mcp_output_path(out, "../../evil name", "x", "png")
  expect_equal(dirname(path), normalizePath(out))
  expect_equal(basename(path), "evil_name.png")
  expect_equal(basename(MVPapp:::mcp_output_path(out, NULL, "s1_plot", "png")), "s1_plot.png")
})

test_that("mvp_mcp_tools() defines the tools", {
  skip_if_not_installed("ellmer")
  tools <- mvp_mcp_tools(output_dir = tempfile())
  nms <- vapply(tools, function(t) t@name, character(1))
  expect_equal(nms, c("mvp_list_templates", "mvp_load_model", "mvp_simulate", "mvp_sensitivity", "mvp_batch",
                      "mvp_exposures", "mvp_plot", "mvp_save_data", "mvp_bundle", "mvp_nca", "mvp_plot_dataset"))
  expect_true(all(nzchar(vapply(tools, function(t) t@description, character(1)))))
  expect_match(tools[[1]](), "2cmt")
})

test_that("the MCP tools run a scenario end to end", {
  skip_if_not_installed("ellmer")
  skip_on_cran() # compiles an mrgsolve model
  out <- tempfile("mcp-out")
  tools <- mvp_mcp_tools(output_dir = out)
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  expect_match(tools$mvp_load_model(template = "1cmt", params = "CL = 3"), "Model m1 compiled")
  expect_error(tools$mvp_simulate(model_id = "m9"), "No model 'm9'")
  txt <- tools$mvp_simulate(model_id = "m1", doses = list(amt = list(100, 50), ii = list(0, 24), n = list(1, 3),
                                                         start = list(0, 24)),
                            end = 96, every = 2, population = list(n = 8, db = "NHANES", age_min = 30, age_max = 40))
  expect_match(txt, "Result s1")
  expect_match(txt, "Population: 8 subjects")
  expect_match(txt, "CL = 3")
  expect_match(tools$mvp_exposures(result_id = "s1", start = 72, end = 96), "AUC")
  res <- tools$mvp_plot(result_id = "s1")
  expect_s3_class(res[[2]], "ellmer::ContentImageInline")
  expect_true(file.exists(file.path(out, "s1_plot.png")))
  expect_match(tools$mvp_bundle(result_id = "s1", file_name = "scenario"), "scenario.zip")
  expect_true(file.exists(file.path(out, "scenario.zip")))
  expect_match(tools$mvp_save_data(result_id = "s1"), "s1_data.csv")
  expect_match(tools$mvp_sensitivity(model_id = "m1", param = "CL", values = list(1, 2), doses = list(amt = 100), end = 24),
               "CL varied")
  expect_match(tools$mvp_batch(model_id = "m1", doses = list(amt = 100), end = 24, include = c("CL", "V")), "pct_change")
  expect_s3_class(tools$mvp_plot(result_id = "s3", type = "spider")[[2]], "ellmer::ContentImageInline")
  expect_error(tools$mvp_bundle(result_id = "s3"), "mvp_simulate")
})

test_that("the MCP dataset tools plot and run NCA on a CSV file", {
  skip_if_not_installed("ellmer")
  out <- tempfile("mcp-out")
  tools <- mvp_mcp_tools(output_dir = out)
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  d <- data.frame(ID = rep(1:2, each = 7), TIME = rep(c(0, 0.5, 1, 2, 4, 8, 12), 2),
                  DV = c(0, 4, 6, 5, 3, 1.5, 0.7, 0, 5, 7, 6, 3.5, 1.6, 0.8),
                  EVID = rep(c(1, 0, 0, 0, 0, 0, 0), 2), AMT = rep(c(100, 0, 0, 0, 0, 0, 0), 2))
  csv <- tempfile(fileext = ".csv")
  utils::write.csv(d, csv, row.names = FALSE)
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  res <- suppressMessages(tools$mvp_plot_dataset(data_file = csv, x = "TIME", y = "DV"))
  expect_s3_class(res[[2]], "ellmer::ContentImageInline")
  expect_match(suppressMessages(tools$mvp_plot_dataset(data_file = csv, x = "TIME", y = "DV", kind = "individual",
                                                       all_pages = TRUE)), "individual_plots.pdf")
  expect_error(tools$mvp_plot_dataset(data_file = "nope.csv", x = "TIME", y = "DV"), "File not found")
  skip_if_not_installed("NonCompart")
  skip_if_not_installed("ncar")
  expect_match(tools$mvp_nca(data_file = csv), "NCA of 2 profiles")
  expect_true(file.exists(file.path(out, "nca_results.csv")))
})
