#' @name run_mvp
#'
#' @title
#' Launch Model Visualization Platform App
#'
#' @description
#' `run_mvp()` launches the MVP app. `mvp_app()` returns the app as a Shiny app
#' object without running it, e.g. for deployment on Posit Connect or
#' shinyapps.io (an `app.R` containing `MVPapp::mvp_app()` is sufficient).
#'
#' The app is evaluated in its own environment (whose parent gives access to
#' MVPapp and its key dependencies), so neither the global environment nor the
#' search path is modified. Global options changed by the app are set when it
#' starts and restored when it stops.
#'
#' @param appDir Character. Directory containing the app's `app.R`. Defaults to the
#'   copy installed with MVPapp and rarely needs changing.
#' @param insert_watermark Logical. Default TRUE. Set to FALSE to remove the "For Internal Use Only" watermark from simulation plots and NCA reports.
#' @param max_dataset_size Numeric. Default 200. Maximum upload dataset size in MB.
#' @param authentication_code Character. Default NA_character_. Provide a string (e.g., password) to password-lock the entire app.
#' @param internal_version Logical. Default TRUE. Set to FALSE when hosting the app outside an internal deployment
#'   (e.g. on AWS or shinyapps.io): the help text for locked models then points to GitHub instead, and it
#'   selects the external Apollo endpoint (internal deployments only).
#' @param pw_models_path Character. Default NA_character_. Path to an R file defining password-gated models
#'   (see `system.file("shiny/passworded_models_example.R", package = "MVPapp")` and `vignette("supply-passwords")`).
#' @param llm_choices Character vector of LLM providers offered in the app; the first one is selected by default.
#'   Defaults to all supported providers: "Claude", "Gemini", "OpenAI", "OpenRouter", "OpenAI-Compatible", "DeepSeek",
#'   "Azure OpenAI" and "AWS Bedrock". Internal-deployment providers (e.g. "PMx Co-Modeler", "Apollo") are also accepted.
#' @param api_upload Character. Default NA_character_. API upload URL when using Dify-based workflows (internal deployment only)
#' @param api_chat Character. Default NA_character_. Base URL required when using OpenAI-Compatible providers,
#'   e.g. "https://api.moonshot.ai/v1" ("/chat/completions" is appended automatically)
#' @param user_id Character. Default MVP_user. User ID for LLMs
#' @param reuse_context Logical. Default FALSE. Set to TRUE to re-use same conversation during retries.
#' @param model_gemini,model_openai,model_anthropic,model_deepseek,model_aws Character. Default NA: the provider's
#'   current default model, as chosen by the 'ellmer' package. Model for Gemini, OpenAI / ChatGPT, Anthropic / Claude,
#'   DeepSeek and AWS Bedrock. See "AI translation models" in Details.
#' @param model_openrouter Character. Default "openrouter/free" (OpenRouter's router to its free models). Model for
#'   OpenRouter.
#' @param model_openai_compatible,model_azure Character. Default NA. Model (deployment) name for OpenAI-compatible
#'   providers and Azure OpenAI; these have no default model, so set it here, in the app or as described in
#'   "AI translation models" in Details.
#' @param model_apollo Character. Default claude_4_6_sonnet. Model for Apollo (internal deployment only).
#' @param temperature Numeric. Default NA: not sent, so the model's own default applies. Between 0 (more
#'   deterministic) and 1 (more creative). Many newer models do not accept it: the request is then sent without
#'   it, with a notification.
#' @param llm_seed Numeric. Default 42. Seed number for LLMs (not all models support this).
#' @param model_lang Character. Default "mrgsolve" (the first element). Model translation language: "mrgsolve",
#'   "nonmem" (for testing only) or "rxode2" (for testing only).
#' @param prompts_path Character. Path to an R file defining the LLM prompts. Defaults to the prompts installed with
#'   MVPapp. See `vignette("automatic-translation")` for more information.
#' @param show_debugging_msg Logical. Default FALSE. Set to TRUE to output verbose working messages in the console, useful for debugging.
#'   AI translation responses are then also kept for review (see Details).
#' @param brand_color Character. Default NULL (the default navy). A colour, e.g. `"#F36633"` or `"orange"`, used for the
#'   navbar, active tab, box headers, table headers and loading spinners. See "Branding" in Details.
#' @param brand_text_color Character. Default NULL. Colour of the text on `brand_color` (navbar and box headers). By
#'   default white or black is chosen for readability. Ignored if `brand_color` is NULL.
#' @param brand_logo Character. Default NULL (no logo). Path to an image file (png, jpg, svg, ...) or a web URL, shown
#'   in the navbar in front of the page title.
#' @param brand_favicon Character. Default NULL (the MVP icon shipped with the package). Path to an image file (png, ico, svg) or a web URL, used
#'   as the browser tab icon.
#' @param page_title Character. Default NULL ("Model Visualization Platform (MVP)"). Title shown in the navbar. When
#'   set, it is also used as the browser tab title.
#' @param session_file Character. Optional path to a session file (`.rds`) to load when the app starts, as with
#'   the "Load Session" button, e.g. from [mvp_save_session()]. [mvp_open_in_app()] uses it.
#' @param ... For `run_mvp()`, [shiny::runApp()] arguments (e.g. `launch.browser`,
#'        `port`). `launch.browser` defaults to `TRUE` here, so the app opens in your
#'        web browser (also from RStudio, which would otherwise use its viewer pane);
#'        use `launch.browser = FALSE` to turn that off. Any other named arguments are
#'        passed to the app.
#'
#' @details
#' **Objects kept for debugging.** MVPapp does not write to the global
#' environment. Objects useful for debugging are kept in an internal
#' environment, `MVPapp:::.mvp_state`, and remain available in the R session
#' after the app is closed. List them with `ls(MVPapp:::.mvp_state)`:
#' * `deps_env`: an internal cache used to run the app; not useful for debugging.
#' * With `show_debugging_msg = TRUE`, AI translation responses: `llm_result`
#'   (initial translation), `llm_refine` (latest retry that still failed),
#'   `llm_success` (Dify's reply when told the code compiled), `branch_model` / `branch_refine` (raw
#'   answers before cleaning) and `ellmer_chat_response` /
#'   `dify_chat_response` (raw chat responses).
#'
#' **AI translation models.** MVPapp does not fix model names, which change every few months. For
#' each provider, the model used is, in order: the one entered in the app's translation settings
#' (gear button) or given as the `model_*` argument; the R option `MVPapp.<argument>` (e.g.
#' `options(MVPapp.model_anthropic = "...")`); the environment variable `MVPAPP_<ARGUMENT>` (e.g.
#' `MVPAPP_MODEL_ANTHROPIC` in `.Renviron`, convenient for deployments); otherwise the provider's
#' current default model chosen by 'ellmer'. OpenAI-compatible providers and Azure OpenAI have no
#' default model, so one of these must be set for them.
#'
#' **Branding.** For a company deployment, the title, colour, logo and favicon can be set when
#' launching, without editing any package files. Each is optional; with all of them left at
#' `NULL` the app looks as it always did.
#' ```
#' run_mvp(brand_color   = "#F36633",
#'         brand_logo    = "path/to/company_logo.png",
#'         brand_favicon = "path/to/favicon.png",
#'         page_title    = "Company Model Visualization Platform")
#' ```
#' Image files are read from where they are and served by the app, so they do not need to be
#' inside the package (a web URL also works). A logo with a transparent background and a
#' height of about 30 pixels or more works best. `brand_color` replaces the navy in the
#' navbar, the active tab, the headers and borders of the panels, the data table headers and the
#' loading spinners. The same arguments work with `mvp_app()` for hosted deployments.
#'
#' **Hosting and security.** MVPapp evaluates R and C++ model code supplied
#' in the browser, so anyone who can open the app can run code on the server
#' under the server account. `authentication_code` and the model passwords
#' are a convenience to limit access to the interface and to hide models, not
#' a security boundary: host the app only for trusted users, in a sandboxed
#' account or container. The same applies to AI translation: its output is
#' compiled automatically, and compiling mrgsolve code can itself run
#' commands, so do not translate documents from untrusted sources on a
#' shared server.
#'
#' Without installing MVPapp (e.g. where package installation is restricted),
#' the development version can also be launched from GitHub, provided its
#' dependencies are installed:
#' `shiny::runGitHub("MVPapp", "stevechoy", subdir = "inst/shiny")`.
#'
#' @returns `run_mvp()` is called for its side effect of launching the app and
#'   returns the value of [shiny::runApp()] invisibly once the app is closed.
#'   `mvp_app()` returns a Shiny app object (class `shiny.appobj`).
#'
#' @examples
#' if (interactive()) {
#'   run_mvp(insert_watermark = FALSE) # remove watermarks
#'
#'   # Other examples:
#'   # run_mvp(launch.browser = FALSE) # do not open a browser (argument passed to runApp)
#'   # run_mvp(authentication_code = "some_password") # Password-lock the site,
#'   #                                                # could be useful in deployment
#'   # run_mvp(pw_models_path = "path/to/your/private/models.R") # see
#'   #   system.file("shiny/passworded_models_example.R", package = "MVPapp")
#'   # run_mvp(llm_choices = "Claude", temperature = 0) # Claude only, with its default model
#'   #   and a temperature of 0 (where the model accepts it)
#' }
#'
#' # App object, e.g. as the only line of an app.R file for deployment:
#' app <- mvp_app(insert_watermark = FALSE)
#' @seealso
#' \url{https://stevechoy.github.io/MVPapp/articles/supply-passwords.html}
#' \url{https://stevechoy.github.io/MVPapp/articles/automatic-translation.html}
#' \code{\link[ellmer]{chat}} for LLM chat interface.
#' @export
mvp_app <- function(appDir                  = system.file("shiny", package = "MVPapp"),
                    insert_watermark        = TRUE,
                    max_dataset_size        = 200,
                    authentication_code     = NA_character_,
                    internal_version        = TRUE,
                    pw_models_path          = NA_character_,
                    llm_choices             = c("Claude", "Gemini", "OpenAI", "OpenRouter", "OpenAI-Compatible", "DeepSeek", "Azure OpenAI", "AWS Bedrock"),
                    api_upload              = NA_character_,
                    api_chat                = NA_character_, 
                    user_id                 = "MVP_user",
                    reuse_context           = FALSE, # Re-use same conversation to keep original context for better re-iteration answers
                    model_gemini            = NA_character_, # NA: the provider's default model (via ellmer)
                    model_openai            = NA_character_,
                    model_anthropic         = NA_character_,
                    model_openrouter        = "openrouter/free", # OpenRouter's router to its free models
                    model_openai_compatible = NA_character_, # required for this provider
                    model_deepseek          = NA_character_,
                    model_apollo            = "claude_4_6_sonnet", # For internal deployment only
                    model_azure             = NA_character_, # required for this provider
                    model_aws               = NA_character_,
                    temperature             = NA_real_,   # NA: not sent (the model's default)
                    llm_seed                = 42,
                    model_lang              = c("mrgsolve", "nonmem", "rxode2"),
                    prompts_path            = system.file("shiny/prompts.R", package = "MVPapp"),
                    show_debugging_msg      = FALSE,
                    brand_color             = NULL,
                    brand_text_color        = NULL,
                    brand_logo              = NULL,
                    brand_favicon           = NULL,
                    page_title              = NULL,
                    session_file            = NA_character_,
                    ...) {

  # Collect the app settings (all named arguments except appDir) plus any extra
  # named arguments passed via ...
  params <- mget(setdiff(names(formals(mvp_app)), c("appDir", "...")), envir = environment())
  extra  <- list(...)
  extra  <- extra[nzchar(names(extra) %||% character(length(extra)))]
  params <- c(params, extra[!names(extra) %in% names(params)])
  params <- resolve_branding(params) # validates the optional branding settings

  # Evaluate the app in its own environment instead of the global environment.
  # Its parent exposes MVPapp (including internal helpers), the package
  # datasets, and the exports of shiny, shinyBS, dplyr, mrgsolve, ggplot2,
  # rlang and magrittr, without attaching any packages.
  app_env <- new.env(parent = mvp_deps_env())
  for (i in names(params)) {
    if (!is.null(params[[i]])) {
      assign(i, params[[i]], envir = app_env)
    }
  }

  # shinyBS registers its JS/CSS resource path when attached; register it
  # explicitly so popovers work without calling library(shinyBS)
  shiny::addResourcePath("sbs", system.file("www", package = "shinyBS"))

  app_file <- file.path(appDir, "app.R")
  if (!file.exists(app_file)) {
    stop("Could not find app.R in appDir: ", appDir, call. = FALSE)
  }
  eval(parse(file = app_file, keep.source = FALSE, encoding = "UTF-8"), envir = app_env)
}

#' @rdname run_mvp
#' @export
run_mvp <- function() {
  # Same arguments as mvp_app() (formals copied below); split ... into
  # shiny::runApp() arguments and app settings
  args <- mget(setdiff(names(formals(mvp_app)), "..."), envir = environment())
  dots <- list(...)
  # Open the system browser unless told otherwise (runApp() would use the RStudio viewer pane there)
  if (!"launch.browser" %in% names(dots)) dots$launch.browser <- TRUE
  dot_names   <- names(dots) %||% character(length(dots))
  is_run_arg  <- dot_names %in% names(formals(shiny::runApp))
  app <- do.call(mvp_app, c(args, dots[!is_run_arg]))
  invisible(do.call(shiny::runApp, c(list(appDir = app), dots[is_run_arg])))
}
formals(run_mvp) <- formals(mvp_app)
