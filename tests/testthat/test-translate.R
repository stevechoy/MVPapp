# Your own models: model files, NONMEM translation, compile errors

fixture <- function(name) test_path("fixtures", name)

test_that("model files are recognised as mrgsolve, NONMEM or a model description", {
  expect_equal(MVPapp:::read_model_file(fixture("run1_mrgsolve.cpp"))$kind, "mrgsolve")
  expect_equal(MVPapp:::read_model_file(fixture("run1.ctl"))$kind, "nonmem")
  expect_equal(MVPapp:::read_model_file(fixture("model_description.txt"))$kind, "document")
  # a NONMEM control stream saved as .mod is still NONMEM
  mod_file <- tempfile(fileext = ".mod")
  file.copy(fixture("run1.ctl"), mod_file)
  expect_equal(MVPapp:::read_model_file(mod_file)$kind, "nonmem")
  # code saved from the app's editor: the model_code string, read without evaluating the file
  editor <- tempfile(fileext = ".R")
  writeLines(c("## Notes", "model_code <- \"$PARAM CL = 1\n$CMT A\"", "model_object <- mrgsolve::mcode('Model-1-x', model_code)",
               "stop('this file must not be run')"), editor)
  m <- MVPapp:::read_model_file(editor)
  expect_equal(m$kind, "mrgsolve")
  expect_equal(m$code, "$PARAM CL = 1\n$CMT A")
  expect_error(MVPapp:::read_model_file("nope.cpp"), "File not found")
  expect_error(MVPapp:::read_model_file(tempfile(fileext = ".docx")), "File not found")
})

test_that("NONMEM final estimates are read from the .ext file", {
  est <- mvp_nonmem_estimates(fixture("run1.ext"))
  expect_equal(est$name, c("THETA1", "THETA2", "THETA3", "SIGMA(1,1)", "OMEGA(1,1)", "OMEGA(2,2)", "OMEGA(3,3)"))
  expect_equal(est$value, c(1.1, 3.2, 28.5, 0.018, 0.12, 0.08, 0.05))
  expect_false(any(est$fixed))
  expect_equal(MVPapp:::find_ext_file(fixture("run1.ctl")), fixture("run1.ext"))
  expect_null(MVPapp:::find_ext_file(fixture("model_description.txt")))
})

test_that("translation prompts are the app's prompts, filled in", {
  p <- mvp_translation_prompt(fixture("run1.ctl"))
  expect_s3_class(p, "mvp_prompt")
  env <- new.env(); sys.source(system.file("shiny", "prompts.R", package = "MVPapp"), envir = env)
  expect_identical(p$system, env$mrgsolve_translation_system_prompt)
  expect_match(p$user, env$mrgsolve_translation_long_user_prompt, fixed = TRUE)
  expect_match(p$user, "ADVAN2 TRANS2", fixed = TRUE)
  expect_match(p$user, "<final_estimates", fixed = TRUE) # from run1.ext
  expect_match(p$user, "28.5", fixed = TRUE)
  fix <- mvp_translation_prompt(code = "$PARAM CL = 1", error = "error: 'B' was not declared")
  expect_identical(fix$system, env$mrgsolve_refine_system_prompt)
  expect_match(fix$user, "<error_message>\nerror: 'B' was not declared", fixed = TRUE)
  expect_output(print(p), "translate to mrgsolve")
  expect_error(mvp_translation_prompt(fixture("run1_mrgsolve.cpp")), "already mrgsolve")
  expect_error(mvp_translation_prompt(code = "x"), "error")
  # your own prompts file
  own <- tempfile(fileext = ".R")
  writeLines(c("mrgsolve_translation_system_prompt <- 'MY SYSTEM'", "mrgsolve_translation_long_user_prompt <- 'MY TASK'",
               "mrgsolve_refine_system_prompt <- 'MY FIX'", "mrgsolve_refine_long_user_prompt <- 'FIX IT'"), own)
  expect_equal(mvp_translation_prompt(fixture("model_description.txt"), prompts_path = own)$system, "MY SYSTEM")
  bad <- tempfile(fileext = ".R"); writeLines("x <- 1", bad)
  expect_error(mvp_translation_prompt(fixture("run1.ctl"), prompts_path = bad), "does not define")
  # a document attached to the AI chat: the app's prompts, nothing read from disk
  att <- mvp_translation_prompt(attachment = "Smith2021.pdf")
  expect_identical(att$system, env$mrgsolve_translation_system_prompt)
  expect_match(att$user, env$mrgsolve_translation_long_user_prompt, fixed = TRUE)
  expect_match(att$user, "'Smith2021.pdf', which the user attached", fixed = TRUE)
  expect_match(att$user, "tables, equations, figures", fixed = TRUE)
  # a description given as text
  txt <- mvp_translation_prompt(text = c("One compartment.", "CL = 4.2 L/h, V = 35 L."))
  expect_match(txt$user, "<model_file name=\"model description\">\nOne compartment.\nCL = 4.2 L/h", fixed = TRUE)
  expect_error(mvp_translation_prompt(), "`file`, `text` or `attachment`")
  # an attached NONMEM control stream (.ctl, .mod or .lst, as in the app): final estimates, or ask for the .ext
  nm <- mvp_translation_prompt(attachment = "run7.mod")$user
  expect_match(nm, "NONMEM control stream 'run7.mod'", fixed = TRUE)
  expect_match(nm, "ask the user for the .ext file", fixed = TRUE)
})

test_that("model files are recognised with the app's file conventions", {
  kinds <- vapply(c("a.ctl", "a.MOD", "a.lst", "a.cpp", "a.pdf", "a.txt", "notes.md"), MVPapp:::model_kind_from_name, "")
  expect_equal(unname(kinds), c("nonmem", "nonmem", "nonmem", "mrgsolve", "document", "document", "document"))
  # interchangeable plain-text extensions (the app's upload checks)
  expect_equal(MVPapp:::normalize_text_ext(c(".ctl", ".mod", ".cpp", ".lst", ".txt", ".pdf")),
               c(".txt", ".txt", ".txt", ".txt", ".txt", ".pdf"))
  # a .mod control stream without NONMEM-only blocks is still NONMEM
  f <- tempfile(fileext = ".mod")
  writeLines(c("$PROBLEM minimal", "$PK", "CL = THETA(1)", "$THETA 1"), f)
  expect_equal(MVPapp:::read_model_file(f)$kind, "nonmem")
  g <- tempfile(fileext = ".txt"); file.copy(f, g)
  expect_equal(MVPapp:::read_model_file(g)$kind, "document")   # by content only: no NONMEM-only block
})

test_that("mvp_model() reads model files and reports compiler errors", {
  skip_on_cran() # compiles mrgsolve models
  mod <- mvp_model(file = fixture("run1_mrgsolve.cpp"))
  expect_equal(unlist(as.list(mrgsolve::param(mod))), c(KA = 1.1, CL = 3.2, V = 28.5))
  err <- tryCatch(mvp_model(code = "$PARAM CL = 1\n$CMT A\n$ODE dxdt_A = -CL * B;"), error = function(e) e)
  expect_s3_class(err, "mvp_compile_error")
  expect_match(conditionMessage(err), "B\\W* was not declared")   # quotes are curly in UTF-8 locales
  expect_false(grepl("using C\\+\\+ compiler", err$details))
  expect_warning(mvp_model(code = "$PARAM CL = 1\n$CMTT A\n$CMT B"), "CMTT")
  expect_error(mvp_model(file = fixture("model_description.txt")), "mvp_translate")
  local_mocked_bindings(has_nonmem2mrgsolve = function() FALSE)
  expect_error(mvp_model(file = fixture("run1.ctl")), "NONMEM model.*mvp_translate")
})

test_that("mvp_model() translates a NONMEM model with nonmem2mrgsolve when it can", {
  skip_on_cran() # compiles an mrgsolve model
  code <- paste(readLines(fixture("run1_mrgsolve.cpp")), collapse = "\n")
  local_mocked_bindings(has_nonmem2mrgsolve = function() TRUE,
                        translate_nonmem = function(file, ext_file = NULL) code)
  mod <- mvp_model(file = fixture("run1.ctl"))
  expect_equal(mrgsolve::param(mod)$V, 28.5)
  cmp <- MVPapp:::compare_with_nonmem(mod, mvp_nonmem_estimates(fixture("run1.ext")))
  expect_equal(cmp$mrgsolve, c("KA", "CL", "V", "PROP", "EKA", "ECL", "EV"))
})

test_that("mvp_translate() runs the app's translate-compile-fix loop with an ellmer chat", {
  skip_on_cran() # compiles mrgsolve models
  skip_if_not_installed("ellmer")
  good <- paste(readLines(fixture("run1_mrgsolve.cpp")), collapse = "\n")
  bad  <- sub("CENT / Vi", "CENT / Vx", good, fixed = TRUE)
  answers <- c(paste0("Here is the model:\n```cpp\n", bad, "\n```"), good)
  sent <- character(0); systems <- character(0)
  chat <- structure(list(
    set_system_prompt = function(value) systems <<- c(systems, value),
    chat = function(prompt, echo = NULL) { sent <<- c(sent, prompt); answers[length(sent)] }
  ), class = c("Chat", "R6"))
  mod <- suppressMessages(mvp_translate(fixture("run1.ctl"), chat = chat))
  expect_true(mrgsolve::is.mrgmod(mod))
  expect_length(sent, 2)                          # translation, then one fix
  expect_match(sent[2], "Vx\\W* was not declared")  # the compiler's error was sent back
  expect_match(systems[2], "correct the model code") # with the app's refine prompt
  expect_identical(attr(mod, "mrgsolve_code"), good)
  chat_bad <- structure(list(set_system_prompt = function(value) NULL, chat = function(prompt, echo = NULL) bad),
                        class = c("Chat", "R6"))
  expect_error(suppressMessages(mvp_translate(fixture("run1.ctl"), chat = chat_bad, max_retries = 1)),
               "did not compile after 1 fixes")
  expect_error(mvp_translate(fixture("run1.ctl"), chat = list()), "ellmer chat")
})
