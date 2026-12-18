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
  expect_equal(normalizePath(dirname(path)), normalizePath(out))
  expect_equal(basename(path), "evil_name.png")
  expect_equal(basename(MVPapp:::mcp_output_path(out, NULL, "s1_plot", "png")), "s1_plot.png")
})

test_that("mvp_mcp_tools() defines the tools", {
  skip_if_not_installed("ellmer")
  tools <- mvp_mcp_tools(output_dir = tempfile())
  nms <- vapply(tools, function(t) t@name, character(1))
  expect_equal(nms, c("mvp_list_templates", "mvp_translate", "mvp_load_model", "mvp_simulate", "mvp_sensitivity", "mvp_batch",
                      "mvp_exposures", "mvp_plot", "mvp_save_data", "mvp_bundle", "mvp_nca", "mvp_plot_dataset",
                      "mvp_compare", "mvp_target", "mvp_open_in_app", "mvp_fetch_paper", "mvp_prepare_data",
                      "mvp_data_summary", "mvp_population", "mvp_guide"))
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

test_that("the MCP tools load the user's own models: files, NONMEM translation and compile errors", {
  skip_if_not_installed("ellmer")
  skip_on_cran() # compiles mrgsolve models
  fixture <- function(name) normalizePath(test_path("fixtures", name))
  out <- tempfile("mcp-out")
  tools <- mvp_mcp_tools(output_dir = out, max_retries = 2)
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  good <- paste(readLines(fixture("run1_mrgsolve.cpp")), collapse = "\n")
  bad  <- sub("CENT / Vi", "CENT / Vx", good, fixed = TRUE)

  # an mrgsolve file: compiled directly, code kept in the output folder
  # NONMEM and rxode2 translations: the app's prompts, then the code is checked and saved
  rx_task <- tools$mvp_translate(target = "rxode2", attachment = "paper.pdf")
  expect_match(rx_task, "TRANSLATION TO rxode2", fixed = TRUE)
  expect_match(rx_task, "expert pharmacometrician and rxode2", fixed = TRUE)
  expect_match(tools$mvp_translate(target = "nonmem", model_file = fixture("model_description.txt")),
               "TRANSLATION TO NONMEM")
  expect_match(tools$mvp_translate(target = "rxode2", code = "f <- function() 1", translated_from = "paper.pdf"),
               "CHECK FAILED")
  ctl <- paste("$PROBLEM x", "$PK", "CL = THETA(1)", "$ERROR", "Y = F", "$THETA 2", sep = "\n")
  saved <- tools$mvp_translate(target = "nonmem", code = ctl, translated_from = "Lee2024.pdf")
  path <- sub(".*saved to (.*\\.ctl)\\..*", "\\1", strsplit(saved, "\n")[[1]][1])
  expect_equal(basename(path), "Lee2024_nonmem.ctl")
  expect_equal(readLines(path), strsplit(ctl, "\n")[[1]])
  expect_error(tools$mvp_translate(target = "rxode2"), "attachment")

  txt <- tools$mvp_load_model(model_file = fixture("run1_mrgsolve.cpp"))
  expect_match(txt, "Model m1 compiled")
  expect_true(file.exists(file.path(out, "run1_mrgsolve_mrgsolve.cpp")))

  # a NONMEM model without nonmem2mrgsolve: the assistant gets the app's prompts and the estimates
  local_mocked_bindings(has_nonmem2mrgsolve = function() FALSE)
  req <- tools$mvp_load_model(model_file = fixture("run1.ctl"))
  expect_match(req, "^TRANSLATION NEEDED")
  expect_match(req, "not installed")
  env <- new.env(); sys.source(system.file("shiny", "prompts.R", package = "MVPapp"), envir = env)
  expect_match(req, substr(trimws(env$mrgsolve_translation_system_prompt), 1, 80), fixed = TRUE)
  expect_match(req, "<final_estimates", fixed = TRUE)
  expect_match(req, "translated_from", fixed = TRUE)
  expect_match(tools$mvp_load_model(model_file = fixture("model_description.txt")), "^TRANSLATION NEEDED")
  # a paper attached to the conversation: the assistant reads it, the tool gives the app's instructions
  att <- tools$mvp_load_model(attachment = "Smith2021.pdf")
  expect_match(att, "^TRANSLATION NEEDED. 'Smith2021.pdf' is attached")
  expect_match(att, substr(trimws(env$mrgsolve_translation_system_prompt), 1, 80), fixed = TRUE)
  expect_match(att, "`translated_from` = 'Smith2021.pdf'", fixed = TRUE)
  expect_false(any(grepl("Smith2021", list.files(out))))   # nothing read or written
  expect_match(tools$mvp_load_model(attachment = "run7.ctl"), "NONMEM control stream 'run7.ctl'", fixed = TRUE)
  cpp <- tools$mvp_load_model(attachment = "pk.cpp")      # mrgsolve code already
  expect_match(cpp, "no translation is needed")
  expect_false(grepl("TRANSLATION NEEDED", cpp))

  # the assistant's translation does not compile: errors and the app's fixing prompt come back
  fix <- tools$mvp_load_model(code = bad, translated_from = fixture("run1.ctl"))
  expect_match(fix, "^DID NOT COMPILE \\(fix 1 of 2\\)")
  expect_match(fix, "Vx\\W* was not declared|undeclared identifier \\W*Vx")  # gcc or clang (macOS) wording
  expect_match(fix, substr(trimws(env$mrgsolve_refine_system_prompt), 1, 60), fixed = TRUE)
  # fixed: compiled, compared with the NONMEM final estimates
  ok <- tools$mvp_load_model(code = good, translated_from = fixture("run1.ctl"))
  expect_match(ok, "Model m2 compiled, translated from run1.ctl")
  expect_match(ok, "NONMEM final estimates")
  expect_false(grepl("NOT FOUND", ok))
  expect_true(file.exists(file.path(out, "run1_mrgsolve.cpp")))
  expect_match(tools$mvp_simulate(model_id = "m2", doses = list(amt = 100), end = 24), "Result s1")
  # an estimate that does not match is flagged
  off <- sub("V = 28.5", "V = 30", good, fixed = TRUE)
  expect_match(tools$mvp_load_model(code = off, translated_from = fixture("run1.ctl")), "NOT FOUND")
  # translated from an attachment (a name, not a path): compiled and the code saved under its name
  from_att <- tools$mvp_load_model(code = good, translated_from = "Smith2021.pdf")
  expect_match(from_att, "translated from Smith2021.pdf")
  expect_true(file.exists(file.path(out, "Smith2021_mrgsolve.cpp")))
  # after max_retries failed fixes, stop and ask the user
  tools$mvp_load_model(code = bad)
  tools$mvp_load_model(code = bad)
  expect_match(tools$mvp_load_model(code = bad), "Stop here")

  # with nonmem2mrgsolve (and the .ext next to the control stream), translated automatically
  local_mocked_bindings(has_nonmem2mrgsolve = function() TRUE, translate_nonmem = function(file, ext_file = NULL) good)
  auto <- tools$mvp_load_model(model_file = fixture("run1.ctl"))
  expect_match(auto, "translated from run1.ctl with nonmem2mrgsolve")
  expect_false(grepl("NOT FOUND", auto))
})

test_that("the plugin's copy of the assistant guide is the package's", {
  plugin_skill <- test_path("..", "..", "claude-plugin", "skills", "mvpapp")
  skip_if_not(dir.exists(plugin_skill), "not in the source tree")
  guide <- system.file("ai", package = "MVPapp")
  files <- list.files(guide, recursive = TRUE)
  expect_setequal(files, c("SKILL.md", "references/mcp-tools.md", "references/publications.md",
                           "references/r-functions.md"))
  for (f in files) expect_identical(readLines(file.path(plugin_skill, f)), readLines(file.path(guide, f)), info = f)
  mkt <- test_path("..", "..", ".claude-plugin", "marketplace.json")
  expect_true(file.exists(mkt))
})

test_that("mvp_mcp_config() gives the settings and adds them to Claude Desktop's file", {
  cfg <- utils::capture.output(res <- mvp_mcp_config("~/MVP-outputs", config_file = tempfile()))
  home <- MVPapp:::full_path("~")
  expect_false(grepl("~", home, fixed = TRUE))                     # a full path, not ~
  expect_match(res$desktop_json, "\"mvpapp\"", fixed = TRUE)
  expect_match(res$desktop_json, paste0("mvp_mcp_server(output_dir = '", home, "/MVP-outputs')"), fixed = TRUE)
  expect_match(res$desktop_json, '"args": ["--no-init-file", "-e", ', fixed = TRUE)
  expect_equal(res$args[1], "--no-init-file")                     # .Rprofile output cannot break the protocol
  expect_match(res$claude_code, "^claude mcp add mvpapp ")
  expect_match(res$claude_code, "--no-init-file -e", fixed = TRUE)
  skip_if_not_installed("jsonlite")
  expect_true(jsonlite::validate(res$desktop_json))
  f <- tempfile(fileext = ".json")
  writeLines('{"mcpServers": {"other": {"command": "x"}}, "theme": "dark"}', f)
  utils::capture.output(res2 <- mvp_mcp_config("C:\\out", install = TRUE, config_file = f))
  cfg <- jsonlite::read_json(f)
  expect_equal(cfg$theme, "dark")                       # other settings kept
  expect_equal(cfg$mcpServers$other$command, "x")
  expect_equal(unlist(cfg$mcpServers$mvpapp$args), res2$args)
  expect_equal(cfg$mcpServers$mvpapp$env$R_LIBS, res2$env$R_LIBS)
})

test_that("the server's libraries and the Windows home folder are handled", {
  libs <- MVPapp:::server_libs()
  expect_false(any(libs %in% normalizePath(.Library, winslash = "/", mustWork = FALSE)))
  local_mocked_bindings(server_libs = function() c("/a/lib", "/b/lib"))
  utils::capture.output(res <- mvp_mcp_config("/tmp/out", config_file = tempfile()))
  expect_equal(res$env$R_LIBS, paste("/a/lib", "/b/lib", sep = .Platform$path.sep))
  expect_match(res$desktop_json, '"env": {"R_LIBS": "/a/lib', fixed = TRUE)
  expect_match(res$claude_code, '-e R_LIBS="/a/lib', fixed = TRUE)
  local_mocked_bindings(server_libs = function() character())
  utils::capture.output(res <- mvp_mcp_config("/tmp/out", config_file = tempfile()))
  expect_null(res$env)
  expect_false(grepl("env", res$desktop_json))
})

test_that("mvp_mcp_config(test = TRUE) starts the server and reports problems", {
  skip_on_cran()                                         # starts R processes
  skip_if_not_installed("mcptools")
  skip_if_not_installed("ellmer")
  skip_if_not_installed("processx")
  skip_if(!length(find.package("MVPapp", lib.loc = .libPaths(), quiet = TRUE)), "MVPapp is not installed")
  rs <- MVPapp:::rscript_path()
  expect_output(ok <- MVPapp:::mcp_self_test(rs, c("--no-init-file", "-e", "MVPapp::mvp_mcp_server()")), "OK: the server")
  expect_true(ok)
  # something printed before the server starts breaks the connection
  expect_output(ok <- MVPapp:::mcp_self_test(rs, c("--no-init-file", "-e",
                                                   "cat('hello noise', fill = TRUE); MVPapp::mvp_mcp_server()")),
                "PROBLEM.*hello noise")
  expect_false(ok)
  # R's own error is shown (its quotes differ by locale)
  expect_output(ok <- MVPapp:::mcp_self_test(rs, c("--no-init-file", "-e", "NOPE::f()")), "no package called .NOPE.")
  expect_false(ok)
  expect_length(list.files(tempdir(), pattern = "^mcp-test-"), 0)   # its temporary folders are removed
})

test_that("an .Rprofile that prints is why the server starts with --no-init-file", {
  skip_on_cran()
  skip_on_os("windows")                                  # R_PROFILE_USER is not picked up the same way there
  skip_if_not_installed("mcptools")
  skip_if_not_installed("ellmer")
  skip_if_not_installed("processx")
  skip_if(!length(find.package("MVPapp", lib.loc = .libPaths(), quiet = TRUE)), "MVPapp is not installed")
  rs <- MVPapp:::rscript_path()
  prof <- tempfile(fileext = ".R")
  writeLines('cat("hello from .Rprofile\\n")', prof)
  old <- Sys.getenv("R_PROFILE_USER", unset = NA)
  Sys.setenv(R_PROFILE_USER = prof)
  on.exit(if (is.na(old)) Sys.unsetenv("R_PROFILE_USER") else Sys.setenv(R_PROFILE_USER = old), add = TRUE)
  expect_output(ok <- MVPapp:::mcp_self_test(rs, c("-e", "MVPapp::mvp_mcp_server()")), "hello from .Rprofile")
  expect_false(ok)
  expect_output(ok <- MVPapp:::mcp_self_test(rs, c("--no-init-file", "-e", "MVPapp::mvp_mcp_server()")), "OK")
  expect_true(ok)
})

test_that("the MCP tools compare results, give target attainment and the guide", {
  skip_if_not_installed("ellmer")
  skip_on_cran() # compiles an mrgsolve model
  tools <- mvp_mcp_tools(output_dir = tempfile("mcp-out"))
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  expect_match(tools$mvp_guide(), "^---\nname: mvpapp")
  expect_match(tools$mvp_guide(), "# MVPapp with the MCP tools")           # the MCP reference is included
  expect_false(grepl("# MVPapp with R functions", tools$mvp_guide()))      # the R reference is not
  expect_match(tools$mvp_guide(), paste0("These tools run MVPapp ", MVPapp:::mvp_version(), "\\.$"))  # the version
  expect_match(tools$mvp_guide@description, MVPapp:::mvp_version(), fixed = TRUE)
  expect_match(tools$mvp_guide(topic = "publications"), "^# Models from publications")
  expect_error(tools$mvp_guide(topic = "nope"), "topic")
  tools$mvp_load_model(template = "1cmt")
  pop <- list(n = 15, db = "NHANES", age_min = 30, age_max = 50, seed = 2,
              covariates = list(list(name = "CRCL", dist = "normal", mean = 100, sd = 20)))
  expect_match(tools$mvp_simulate(model_id = "m1", doses = list(amt = list(50), ii = list(24), n = list(3)), end = 72,
                                  population = pop), "CRCL")
  tools$mvp_simulate(model_id = "m1", doses = list(amt = list(100), ii = list(24), n = list(3)), end = 72, population = pop)
  expect_match(tools$mvp_target(result_ids = list("s1", "s2"), target = 1, at = list(48, 72)), "n_above")
  expect_match(tools$mvp_target(result_ids = list("s1", "s2"), target = 1, at = list(48, 72), above = FALSE),
               "Subjects below")
  expect_match(tools$mvp_compare(result_ids = list("s1", "s2"), names = list("50 mg", "100 mg"), type = "table"), "100 mg")
  b <- tools$mvp_bundle(result_ids = list("s1", "s2"), names = list("50 mg", "100 mg"), start = 48, end = 72, target = 1)
  expect_match(b, "Comparison bundle saved to .*compare_s1_s2_bundle.zip")
  expect_match(b, "% above the target", fixed = TRUE)
  expect_match(tools$mvp_bundle(result_id = "s1"), "^Reproducible bundle saved to")
  expect_error(tools$mvp_bundle(), "Give `result_id`")
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  expect_s3_class(tools$mvp_compare(result_ids = list("s1", "s2"))[[2]], "ellmer::ContentImageInline")
  expect_s3_class(tools$mvp_compare(result_ids = list("s1", "s2"), type = "exposure", metric = "Cmin")[[2]],
                  "ellmer::ContentImageInline")
  obs <- tempfile(fileext = ".csv")
  utils::write.csv(data.frame(ID = 1, TIME = c(2, 12), DV = c(3, 1)), obs, row.names = FALSE)
  expect_s3_class(tools$mvp_plot(result_id = "s1", target = 1, data_file = obs)[[2]], "ellmer::ContentImageInline")
  # open in app: a session file is written and the app started in the background (not started here)
  local_mocked_bindings(mvp_open_in_app = function(x, x2 = NULL, ..., background) {
    expect_true(background)
    message("MVPapp is running at http://127.0.0.1:1234 (it opens in your browser).")
    structure("http://127.0.0.1:1234", started = TRUE)
  })
  res <- tools$mvp_open_in_app(result_id = "s1", result_id_2 = "s2")
  expect_match(res, "MVPapp is running at http://127.0.0.1:1234.*s1 as Model 1 and s2 as Model 2")
  expect_no_match(res, "PROBLEM")
  # an app that does not answer is reported, with its output
  local_mocked_bindings(mvp_open_in_app = function(x, x2 = NULL, ..., background) {
    warning("MVPapp did not answer at http://127.0.0.1:1234 within 30 seconds. Its output:\nError: no such model",
            call. = FALSE)
    structure("http://127.0.0.1:1234", started = FALSE)
  })
  res <- tools$mvp_open_in_app(result_id = "s1")
  expect_match(res, "PROBLEM: MVPapp did not answer")
  expect_match(res, "no such model")
})

test_that("the MCP tools prepare and summarise datasets and show populations", {
  skip_if_not_installed("ellmer")
  skip_on_cran() # compiles an mrgsolve model
  pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  out <- tempfile("mcp-out")
  tools <- mvp_mcp_tools(output_dir = out)
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  f <- tempfile(fileext = ".csv")
  utils::write.csv(data.frame(SUBJID = rep(1:4, each = 3), TAFD = rep(c(1, 4, 12), 4), DV = c(5, 3, 1, 6, 4, 2, 9, 6, 3, 8, 5, 2),
                              DOSE = rep(c(50, 100), each = 6), WT = rep(c(60, 70, 80, 90), each = 3)), f, row.names = FALSE)
  res <- suppressMessages(tools$mvp_prepare_data(data_file = f, filter = "DOSE == 100", file_name = "high"))
  expect_match(res, "6 rows, 2 subjects")
  expect_true(file.exists(file.path(out, "high.csv")))
  expect_error(suppressMessages(tools$mvp_prepare_data(data_file = f, filter = "DOSE == 1")), "No rows left")
  expect_match(suppressMessages(tools$mvp_data_summary(data_file = f, columns = list("WT"))), "WT\\s+60")
  expect_s3_class(suppressMessages(tools$mvp_plot_dataset(data_file = f, kind = "histogram", columns = list("WT", "DOSE")))[[2]],
                  "ellmer::ContentImageInline")
  expect_error(suppressMessages(tools$mvp_plot_dataset(data_file = f, kind = "general")), "Give `x` and `y`")
  expect_error(suppressMessages(tools$mvp_nca(data_file = f, filter = "DOSE == 7")), "No rows left")
  tools$mvp_load_model(template = "1cmt")
  res <- tools$mvp_simulate(model_id = "m1", doses = list(amt = list(100), ii = list(24), n = list(2)), end = 48, mw = 500,
                            population = list(n = 20, db = "NHANES", seed = 1))
  expect_match(res, "dividing by MW 500")
  expect_match(tools$mvp_population(result_id = "s1"), "Males \\(n = ")
  expect_s3_class(tools$mvp_plot(result_id = "s1", points = TRUE, window_start = 24, window_end = 48)[[2]],
                  "ellmer::ContentImageInline")
  per_subject <- tools$mvp_exposures(result_id = "s1", summarise = FALSE)   # with each subject's covariates
  expect_match(per_subject, "AUC.*AGE.*WT")
  expect_s3_class(tools$mvp_population(result_id = "s1", var = "WT")[[2]], "ellmer::ContentImageInline")
  expect_s3_class(suppressMessages(tools$mvp_plot(result_id = "s1", data_file = f, data_median = TRUE, target_time = 24,
                                                  data_filter = "DOSE in 50, 100"))[[2]], "ellmer::ContentImageInline")
})

test_that("the skill ZIP for the Claude app matches the skill folder", {
  plugin <- test_path("..", "..", "claude-plugin")
  skip_if_not(dir.exists(plugin), "not in the source tree")
  skill <- file.path(plugin, "skills", "mvpapp")
  installer <- file.path(skill, "scripts", "install_mvpapp.sh")
  expect_true(file.exists(installer))
  tmp <- tempfile()
  utils::unzip(file.path(plugin, "mvpapp-skill.zip"), exdir = tmp)
  files <- list.files(skill, recursive = TRUE)
  expect_setequal(list.files(file.path(tmp, "mvpapp"), recursive = TRUE), files)
  for (f in files) {   # same text; LF line endings in the ZIP (a CRLF script fails in Linux)
    zipped <- readBin(file.path(tmp, "mvpapp", f), "raw", 1e6)
    expect_false(as.raw(13) %in% zipped, label = paste(f, "has no CR"))
    expect_identical(gsub("\r", "", readLines(file.path(skill, f), warn = FALSE)),
                     readLines(file.path(tmp, "mvpapp", f), warn = FALSE), label = f)
  }
  skip_on_os("windows")
  skip_if(Sys.which("bash") == "")
  expect_equal(system2("bash", c("-n", installer)), 0)   # the installer parses
})

test_that("MCP: a population on its own as a CSV, SIGMA and dosing options (#90, #91, #92)", {
  skip_if_not_installed("ellmer")
  skip_on_cran() # compiles an mrgsolve model
  out <- tempfile("mcp-out")
  tools <- mvp_mcp_tools(output_dir = out)
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  # a population without a simulation, saved as a CSV (#90)
  res <- tools$mvp_population(population = list(n = 50, db = "NHANES", age_min = 18, age_max = 65, prop_male = 0.6,
                                                covariates = list(list(name = "CRCL", dist = "normal", mean = 100,
                                                                       sd = 20))))
  expect_match(res, "New population: 50 subjects, database NHANES, ages 18-65 years, seed 1234")
  csv <- file.path(normalizePath(out), "population_50.csv")
  expect_true(file.exists(csv))
  pop <- utils::read.csv(csv)
  expect_equal(nrow(pop), 50)
  expect_true(all(c("ID", "SEX", "AGE", "WT", "BMI", "CRCL") %in% names(pop)))
  expect_equal(pop$CRCL, mvp_population(50, db = "NHANES", prop_male = 0.6,
                                        covariates = list(CRCL = mvp_covariate("normal", mean = 100, sd = 20)))$CRCL)
  expect_error(tools$mvp_population(), "Give either")
  expect_error(tools$mvp_population(population = list(n = 6000)), "At most 5000")
  # SIGMA over MCP, and the variability used is reported (#91)
  tools$mvp_load_model(template = "1cmt")
  sim <- tools$mvp_simulate(model_id = "m1", doses = list(amt = list(100), ii = list(24), n = list(2)), end = 48,
                            population = list(n = 10), omega = "ECL = 0.2", sigma = "PROP = 0.04")
  expect_match(sim, "Variability used (variances): OMEGA ECL = 0.2, EV = 0.09; SIGMA PROP = 0.04, ADD = 0",
               fixed = TRUE)
  expect_error(tools$mvp_simulate(model_id = "m1", population = list(n = 5), sigma = "NOPE = 1"), "NOPE")
  # the result's population, saved on request
  expect_match(tools$mvp_population(result_id = "s1", save_csv = TRUE), "s1_population.csv")
  # weight-based dosing in sensitivity analyses, reported in "Dosing used" (#92)
  per_kg <- tools$mvp_sensitivity(model_id = "m1", param = "CL", values = list(1, 2), doses = list(amt = list(1)),
                                  end = 24, weight_based = TRUE)
  expect_match(per_kg, "amounts per kg (multiplied by each subject's WT)", fixed = TRUE)
  expect_type(tools$mvp_batch(model_id = "m1", doses = list(amt = list(1)), end = 24, weight_based = TRUE,
                              include = list("CL"), gradient = FALSE), "character")
})
