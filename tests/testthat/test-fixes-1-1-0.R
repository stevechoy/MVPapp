# Fixes for 1.1.0 (#44, #66, #80, #81, #43)

test_that("a replaced model's shared library is unloaded, a shared one is kept (#80)", {
  skip_on_cran() # compiles mrgsolve models
  code <- "$PARAM CL = 1, V = 10\n$CMT CENT\n$ODE dxdt_CENT = -CL / V * CENT;"
  m1 <- mrgsolve::mcode("mvp_dll_test_a", code, quiet = TRUE)
  m2 <- mrgsolve::mcode("mvp_dll_test_b", code, quiet = TRUE)
  loaded <- function(m) m@package %in% names(getLoadedDLLs())
  store <- new.env(parent = emptyenv())

  MVPapp:::track_model_dll(store, "model_1", m1)
  MVPapp:::track_model_dll(store, "llm_1", m1)    # another slot uses the same library
  MVPapp:::track_model_dll(store, "model_1", m2)  # m1 replaced in model_1 but still used by llm_1
  expect_true(loaded(m1))
  MVPapp:::track_model_dll(store, "llm_1", m2)    # now unused: unloaded
  expect_false(loaded(m1))
  expect_true(loaded(m2))

  # an older model object still simulates: mrgsolve loads its library again
  expect_s3_class(mrgsolve::mrgsim_df(m1, end = 2), "data.frame")

  expect_true(MVPapp:::unload_session_dlls(store))
  expect_false(loaded(m2))
  expect_length(ls(store), 0)
  expect_false(MVPapp:::track_model_dll(store, "model_1", NULL)) # not a model: ignored
})

test_that("AI translation test compile and Generate share one build (#66)", {
  skip_on_cran() # compiles an mrgsolve model
  code <- "$PARAM CL = 1, V = 10\n$CMT CENT\n$ODE dxdt_CENT = -CL / V * CENT;"
  editor_code <- MVPapp:::escape_editor_string(code)
  # the test compile uses the code the editor evaluates to
  expect_identical(MVPapp:::unescape_editor_string(editor_code), code)
  expect_identical(MVPapp:::unescape_editor_string(MVPapp:::escape_editor_string("a \"b\" 'c' \\n")),
                   "a \"b\" 'c' \\n")
  name <- paste0("Model-1-", MVPapp:::new_model_suffix())
  test_compile <- MVPapp:::safely_mcode_cache(model = name, code = MVPapp:::unescape_editor_string(editor_code),
                                              recover = TRUE, quiet = TRUE)
  expect_true(mrgsolve::is.mrgmod(test_compile$result))
  # what Generate evaluates: loaded from the cache, same library
  env <- new.env()
  expect_message(
    eval(parse(text = paste0('model_code <- "', editor_code, '"\nmodel_object <- mrgsolve::mcode_cache(\'',
                             name, "', model_code, recover = TRUE)")), envir = env),
    "from cache")
  expect_identical(env$model_object@package, test_compile$result@package)
})

test_that("stored editor code with mcode_cache() also gets a new model name", {
  code <- "model_object <- mrgsolve::mcode_cache('Model-2-old', model_code, recover = TRUE)"
  out <- MVPapp:::rename_stored_models(code)
  expect_match(out, "mrgsolve::mcode_cache\\('Model-2-")
  expect_false(grepl("Model-2-old", out))
  expect_match(MVPapp:::rename_stored_models("mcode('Model-1-x', y)"), "^mcode\\('Model-1-")
})

test_that("batch tables are compared on their values, not their column types (#81)", {
  a <- data.frame(Name = c("CL", "V"), Reference = c("1", "10"), Lower = c("0.5", "5"), Upper = c("1.5", "15"))
  b <- data.frame(Name = c("CL", "V"), Reference = c(1, 10), Lower = c(0.5, 5), Upper = c(1.5, 15))
  expect_identical(rlang::hash(MVPapp:::batch_table_values(a)), rlang::hash(MVPapp:::batch_table_values(b)))
  b$Upper[2] <- 20
  expect_false(identical(rlang::hash(MVPapp:::batch_table_values(a)), rlang::hash(MVPapp:::batch_table_values(b))))
  expect_null(MVPapp:::batch_table_values(NULL))
})

test_that("the app reads OMEGA/SIGMA from the compiled model and has a Reset button (#44)", {
  app <- readLines(system.file("shiny", "app.R", package = "MVPapp"))
  for (m in 1:2) {
    # matrices are read when the model is compiled, not on every parameter change
    expect_false(any(grepl(sprintf("observeEvent\\(changed_reacted_param_model_%d\\(\\), \\{", m), app)))
    expect_true(any(grepl(sprintf("observeEvent\\(inputted_model_%d\\(\\), \\{", m), app)))
    expect_true(any(grepl(sprintf("bsButton\\('reset_iiv_model_%d', 'Reset'", m), app)))
    expect_true(any(grepl(sprintf("observeEvent\\(input\\$reset_iiv_model_%d", m), app)))
  }
  # Reset sits to the left of Update Model (same flex row)
  i_reset  <- grep("bsButton\\('reset_iiv_model_1'", app)
  i_update <- grep("actionButton\\('iiv_action_model_1'", app)
  expect_equal(i_update - i_reset, 1)
})

test_that("dead outputs are gone (#44)", {
  app <- readLines(system.file("shiny", "app.R", package = "MVPapp"))
  expect_false(any(grepl("output\\$descriptive_stats +<-", app)))
  expect_false(any(grepl("output\\$cfbpct_", app)))
})
