# MVPapp: how the code fits together

For anyone working on the package: the maintainer, contributors and AI agents. Pair it with
`dev/decisions.md` (behaviour chosen on purpose), `dev/mcp-map.md` (the MCP server) and
`dev/release.md` (the CRAN release routine). This folder is left out of the package build.

## What the package is

An interactive Shiny app for pharmacometrics, built on mrgsolve. It covers:
- a model editor and simulation;
- parameter sensitivity, NCA and data exploration;
- virtual-population variability;
- optional AI model translation.

Since 1.1.0 it also has a scripting API and routes for AI assistants. It exports:

- **`mvp_app(...)`** returns a `shiny.appobj`, for Posit Connect and shinyapps.io.
- **`run_mvp()`** takes the same arguments (`formals(run_mvp) <- formals(mvp_app)`) and launches
  the app. `session_file =` opens a saved session.
- **The scripting API (`mvp_*`)**: see `vignette("scripting")` and `_pkgdown.yml`.
- **AI assistants:** the skill in `inst/ai/` (the main route) and the MCP server
  (`mvp_mcp_server()`, `mvp_mcp_tools()`, `mvp_mcp_config()`).

All app configuration goes through `mvp_app()` arguments:
- authentication and password-gated models;
- the LLM provider and model names;
- `max_dataset_size` and the watermark;
- optional branding (`brand_*`, `page_title`; all `NULL` keeps the default look).

## The app is one big file evaluated in a custom environment

- **`inst/shiny/app.R`** (about 10k lines) defines `ui` and `server`. Its header says how it is
  organised: sections ending in `----` (RStudio's outline, Ctrl+Shift+O) follow the app's pages,
  and Model 1 and Model 2 have parallel code (a change to one usually needs the other too). It is not a normal
  app directory: `mvp_app()` collects its arguments, assigns the non-NULL ones into
  `app_env <- new.env(parent = mvp_deps_env())`, then runs `eval(parse(app.R), envir = app_env)`.
- **`mvp_deps_env()`** (`R/utils.R`) is the parent. It exposes MVPapp's internals (not just its
  exports), the package datasets, and the exports of shiny, shinyBS, dplyr, mrgsolve, ggplot2,
  rlang and magrittr, without attaching them. So:
  - In `app.R`, write `shiny::req()`, `shiny::updateSliderInput()` and so on where the
    environment would not resolve them. An unqualified `req()` failed once.
  - New helpers in `R/` are visible to the app automatically; no export needed.
  - Settings such as `brand_color` exist in the app's environment only when non-NULL: give
    defaults with `exists()` / `%||%` at the top of `app.R`.
- **Other files in `inst/shiny/`:** `prompts.R` holds the LLM system prompts.
  `passworded_models_example.R` is the example for password-gated models (see
  `vignettes/supply-passwords.Rmd`).

## R files (the Collate order in DESCRIPTION matters: add new files there)

| File | Role |
|---|---|
| `utils-pipe.R`, `utils.R` | pipe re-export; `mvp_deps_env()` and friends, `mvp_safely`, `sampled_times()`, unique per-session model names (`new_model_suffix()`), `nca_dose_vector()` |
| `ui_settings.R` | UI constants and theme; branding helpers |
| `code_templates.R` | template mrgsolve models and editor preambles (the mrgsolve version string is patched in `.onLoad`) |
| `shiny_helpers.R` | widgets and notifications (`safely_showNotification()`: the console outside Shiny) |
| `plot_helpers.R`, `plots_data.R` | ggplot/plotly helpers, the watermark layer, log breaks, data-exploration plots, `print_ind_pages()` |
| `data_utils.R` | dataset checks; `apply_data_options()` and `add_cfb_columns()` (the Data Input page, shared by the app and `mvp_data()`) |
| `simulation.R` | `run_single_sim()`, dosing regimens, covariate sampling, `iterate_batch_runs()` |
| `variability.R` | OMEGA/SIGMA matrices |
| `nca.R` | NCA and exposure metrics (`exposures_table()`), quantiles, PDF reports |
| `sensitivity.R` | tornado and spider plots |
| `llm.R` | the app's AI translation (ellmer, Dify, Apollo, httr2; all in Suggests) |
| `session_state.R` | save and restore an app session |
| `repro_bundle.R` | the reproducible R script / bundle |
| `run_mvp.R` | `mvp_app()`, `run_mvp()` and their docs |
| `api_checks.R`, `api.R`, `api_plots.R`, `api_data.R`, `compare.R` | the scripting API: models, doses, times, populations, `mvp_simulate()` and the `mvp_sim` object (its `print()` shows what was simulated), sensitivity, batch, exposures, plots, datasets, comparisons, targets. They only call the app's helpers |
| `translate.R` | the user's own models: reading files, compiling with readable errors, NONMEM (`.ext` estimates, nonmem2mrgsolve), AI translation prompts and loop |
| `fetch.R` | `mvp_fetch_paper()`: Europe PMC full text and supplements, else the publisher's PDF (all downloads via `fetch_url()`, mocked in tests) |
| `app_session.R` | `mvp_save_session()`, `mvp_open_in_app()`: a scripted simulation as an app session |
| `mcp.R` | the MCP server: see `dev/mcp-map.md` |
| `zzz.R`, `data.R` | `.onLoad`; dataset docs (`cdc.expand`, `who.expand`, `nhanes.filtered`) |

## Other folders

- **`tests/testthat/`:** testthat 3rd edition. There is one file per area, plus regression files
  per review or release (`test-review-*.R`, `test-fixes-1-1-0.R`, `test-fixes-1-1-1.R`).
  - `test-docs-sync.R` checks that the setup instructions repeated across the docs agree. It
    reads the source tree, so R CMD check skips it; run it with `devtools::test()`.
  - Fixtures are in `tests/testthat/fixtures/`.
- **`vignettes/`:** each has a `_Last updated: YYYY-MM-DD_` line: change it whenever the text changes.
  - `scripting.Rmd`: its code is not run on build; the outputs are pasted from real runs and the
    figures are in `vignettes/figures/` (check names before saving: one figure was overwritten once).
  - `using-ai.Rmd`: "Using MVPapp with AI", with non-technical setup first.
  - `automatic-translation.Rmd`, `data-exploration.Rmd`, `supply-passwords.Rmd`.
- **`inst/ai/`:** the skill.
  - `SKILL.md` is the core: rules, workflow, a request phrasebook without R or MCP syntax, and
    assumptions.
  - `references/` holds the syntax: `r-functions.md`, `mcp-tools.md`, `publications.md`.
    Assistants read the core plus one reference.
- **`claude-plugin/` and `.claude-plugin/`:** the Claude plugin marketplace (skill only).
  - `claude-plugin/skills/mvpapp/` must hold exact copies of `inst/ai/`, and a test checks this:
    edit `inst/ai/`, then run `source("claude-plugin/build-skill-zip.R")`, which copies them and
    rebuilds `claude-plugin/mvpapp-skill.zip`.
  - `scripts/install_mvpapp.sh` installs R and MVPapp in an AI sandbox where CRAN is blocked,
    using pinned CRAN releases built from `github.com/cran`. Bump the pins when MVPapp's minimum
    versions change. Shell scripts keep LF endings (`.gitattributes`).
- **`man/figures/readme/`:** the README's screenshots. The README links to them on `master`.
- **`llm-eval/agent-scenarios/`:** fresh agents on plain-language requests, with the expected
  answers in its README. Rerun them after changing the skill, the MCP tools or the AI docs.
- **Left out of the R build (`.Rbuildignore`):** `data-raw/`, `llm-eval/`, `docs/`, `dev/`,
  `.github/`, `README.Rmd`, `_pkgdown.yml` and `cran-comments.md`.
- **CI:** `.github/workflows/R-CMD-check.yaml` (macOS, Windows, Ubuntu devel/release/oldrel-1)
  and `pkgdown.yaml`. Both run on pushes to `master` only: `dev` is checked when it is
  fast-forwarded there.

## Checking changes

- **Comments:** every function in `R/` starts with a comment (or roxygen block) saying what it does;
  keep it so. Delete code rather than comment it out: git keeps the history.

- **The basics:** `devtools::document()`, then `devtools::test()` and `devtools::check()`. The
  target is 0 errors, 0 warnings, and only the notes explained in `cran-comments.md`.
- **Check as CI does:** set `_R_CHECK_SUGGESTS_ONLY_=true` so packages missing from DESCRIPTION
  are hidden. A test that calls an undeclared package (e.g. `cli::`, `withr::`) passes locally but
  fails CI.
- **UI changes:** check them in a browser (`run_mvp()` or a headless one). Unit tests have missed
  UI regressions here.
- **Refactoring:** snapshot the outputs of the functions you touch before and after (same
  inputs, `all.equal()`), then compare the old and new app in a browser. The #77 refactor caught
  a dose-bar regression only in the browser.

## Gotchas learned the hard way

- **The app's dataset is a `data.table`.** `df[, cols, drop = FALSE]` fails on it: use
  `as.data.frame()` in helpers that take app data, and test them with a `data.table`.
- **Observation rows only.**
  - `run_single_sim()` returns observation rows (`evid == 0`) by default.
  - `keep_dose_records = TRUE` keeps dose records at sampled times, for downloads and the repro
    script. Plots and metrics on those results go through `obs_only()`.
- **Zero baselines or references give `NA`/"N/A"**, never 0 or Inf (`pct_change_from`,
  `.ratio`, tornado).
- **Session restore is multi-pass, with timed `shinyjs::delay` steps:**
  - parameters at +500 ms, matrices at +2000 ms, and the pending flag cleared at +4500 ms;
  - outputs on tabs not yet opened are kept alive by `outputOptions(suspendWhenHidden = FALSE)`
    at the end of the server.
  - Hidden tables cannot be clicked: set checkpoint flags directly in tests.
- **Stored model names must be unique per session** (`new_model_suffix()`), or concurrent users
  on one server collide on compiled models.
- **Optional packages (Suggests) are used through `requireNamespace()`** and must degrade
  gracefully. No network calls or API keys in tests or examples. nonmem2mrgsolve is not on CRAN
  (`Additional_repositories`: r-universe).
- **pkgdown's reference index uses topic names**, not Rd file names (`'`%>%`'`, not `pipe`). A
  wrong entry breaks the site build on `master` only: run `pkgdown::check_pkgdown()` first.
- **roxygen2 8 is stricter than 7.3:**
  - never follow `@name` or `@title` with more paragraphs, or it becomes a multi-line title;
  - put `[a, b]` intervals in backticks, or they are read as links.
- **Non-ASCII in R strings:** write escapes (`"\u23f1"`), because R CMD check flags literal
  characters.
- **Compiler messages use curly quotes in UTF-8 locales**, as on CI: tests must not match
  straight quotes, number formatting or PDF internals.
- **GGally 2.2.1:** `ggpairs(mapping = NULL)` fails; pass an empty `ggplot2::aes()`.
- **ggplot2's smoother** chooses a method (loess or GAM) and prints a message unless it is given
  one. `mgcv` is in Suggests for the GAM; without it the code falls back to `lm`, quietly.
- **Windows and stdin.** In the MCP server, another thread is always reading stdin. On Windows,
  anything else that touches stdin then waits, including a child process that inherited it. Start
  child processes with their input connected to nothing. See `dev/mcp-map.md`.
- **mcptools flattens top-level arrays of objects:** nest them in a named object instead.
- **CRAN policy:**
  - no default output paths and no `setwd()`;
  - every `options()` or `par()` change is followed by `on.exit()`;
  - tests open `pdf(NULL)` before building grobs.
