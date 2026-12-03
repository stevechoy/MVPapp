# Changelog

## MVPapp 1.1.0

### New features

- A scripting interface runs MVPapp’s analyses from R code, without the
  app. It uses the app’s own simulation, exposure, plot and bundle code,
  so results match the app
  ([\#84](https://github.com/stevechoy/MVPapp/issues/84)):
  - Models:
    [`mvp_templates()`](https://stevechoy.github.io/MVPapp/reference/mvp_templates.md)
    lists the built-in models by id (e.g. `"2cmt"`),
    [`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md)
    compiles a template, mrgsolve code or a `.cpp` file (optionally with
    new parameter values), and
    [`mvp_params()`](https://stevechoy.github.io/MVPapp/reference/mvp_params.md)
    shows its parameters, compartments, outputs, OMEGA and SIGMA.
  - Inputs:
    [`mvp_dose()`](https://stevechoy.github.io/MVPapp/reference/mvp_dose.md)
    (dosing regimens, combined with
    [`c()`](https://rdrr.io/r/base/c.html)),
    [`mvp_times()`](https://stevechoy.github.io/MVPapp/reference/mvp_times.md)
    (sampling times) and
    [`mvp_population()`](https://stevechoy.github.io/MVPapp/reference/mvp_population.md)
    (subjects sampled from the NHANES, CDC or WHO databases, with extra
    covariates from
    [`mvp_covariate()`](https://stevechoy.github.io/MVPapp/reference/mvp_covariate.md)
    distributions, as the app’s Covariate Distributions, or sampled from
    a dataset’s subjects).
  - Simulation:
    [`mvp_simulate()`](https://stevechoy.github.io/MVPapp/reference/mvp_simulate.md)
    simulates a typical subject or, with a `population`, a population
    with variability;
    [`mvp_sensitivity()`](https://stevechoy.github.io/MVPapp/reference/mvp_sensitivity.md)
    varies one parameter;
    [`mvp_batch()`](https://stevechoy.github.io/MVPapp/reference/mvp_batch.md)
    runs the batch (tornado/spider) analysis;
    [`mvp_exposures()`](https://stevechoy.github.io/MVPapp/reference/mvp_exposures.md)
    gives Cmin, Cmax, Cavg, AUC, Tmax, etc. per subject or run;
    [`mvp_bundle()`](https://stevechoy.github.io/MVPapp/reference/mvp_bundle.md)
    writes the reproducible bundle, also of several compared
    simulations: one ZIP with a folder per simulation, a `compare.R`
    that redraws the comparison (profiles, exposures, percentage above a
    target; the same numbers as
    [`mvp_compare()`](https://stevechoy.github.io/MVPapp/reference/mvp_compare.md)
    and
    [`mvp_target()`](https://stevechoy.github.io/MVPapp/reference/mvp_target.md))
    and a README of what differs between them (also via the `mvp_bundle`
    MCP tool with `result_ids`).
  - Plots and NCA:
    [`mvp_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_plot.md)
    draws the simulation, variability, sensitivity, tornado and spider
    plots, with observed data and a target line;
    [`mvp_data_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_data_plot.md)
    and
    [`mvp_ind_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_ind_plot.md)
    draw the Data Exploration general and individual plots;
    [`mvp_nca()`](https://stevechoy.github.io/MVPapp/reference/mvp_nca.md)
    runs the NCA (with an optional PDF report). Datasets can be given as
    data frames or as file paths.
  - [`mvp_batch()`](https://stevechoy.github.io/MVPapp/reference/mvp_batch.md)
    runs, by default, three values between the reference and each bound
    (`gradient = TRUE`, as the app’s checkbox), so its results support
    spider plots as they are; `gradient = FALSE` runs the bounds only.
  - Comparisons and targets:
    [`mvp_compare()`](https://stevechoy.github.io/MVPapp/reference/mvp_compare.md)
    compares two or more simulations (as Model 1 and Model 2 in the app)
    in one plot, as exposure box plots or as a table;
    [`mvp_target()`](https://stevechoy.github.io/MVPapp/reference/mvp_target.md)
    gives the percentage of subjects above or below a target at given
    times or for an exposure metric, as the app’s Threshold
    Calculations.
  - Datasets:
    [`mvp_data()`](https://stevechoy.github.io/MVPapp/reference/mvp_data.md)
    reads and prepares a dataset as the Data Input page (upper-case
    names, ID/TIME/CMT columns, BLQ and dosing-row filters, change from
    baseline columns, filters);
    [`mvp_data_summary()`](https://stevechoy.github.io/MVPapp/reference/mvp_data_summary.md),
    [`mvp_corr_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_corr_plot.md)
    and
    [`mvp_hist_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_corr_plot.md)
    give the Data Exploration page’s summary statistics, correlation
    plot and covariate histograms.
  - Populations:
    [`mvp_population_summary()`](https://stevechoy.github.io/MVPapp/reference/mvp_population_summary.md)
    and
    [`mvp_population_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_population_summary.md)
    give the Variability page’s summary statistics and plots of the
    sampled subjects.
  - Dosing options:
    [`mvp_dose_options()`](https://stevechoy.github.io/MVPapp/reference/mvp_dose_options.md)
    collects the app’s Transform Dose options (weight-based dosing,
    conversion by molecular weight, modelled infusion duration or rate)
    for the `dose_options` argument of
    [`mvp_simulate()`](https://stevechoy.github.io/MVPapp/reference/mvp_simulate.md),
    [`mvp_sensitivity()`](https://stevechoy.github.io/MVPapp/reference/mvp_sensitivity.md)
    and
    [`mvp_batch()`](https://stevechoy.github.io/MVPapp/reference/mvp_batch.md)
    (also in bundles and app sessions).
  - Observed data:
    [`mvp_observed()`](https://stevechoy.github.io/MVPapp/reference/mvp_observed.md)
    gives observed data the app’s overlay options (compartments, colour,
    median, median by group, points) for the `observed` argument of
    [`mvp_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_plot.md),
    [`mvp_compare()`](https://stevechoy.github.io/MVPapp/reference/mvp_compare.md),
    [`mvp_open_in_app()`](https://stevechoy.github.io/MVPapp/reference/mvp_open_in_app.md)
    and
    [`mvp_save_session()`](https://stevechoy.github.io/MVPapp/reference/mvp_open_in_app.md),
    which also take a plain data frame. `target_time` in
    [`mvp_plot()`](https://stevechoy.github.io/MVPapp/reference/mvp_plot.md)
    and
    [`mvp_compare()`](https://stevechoy.github.io/MVPapp/reference/mvp_compare.md)
    draws a dashed vertical line.
  - Back to the app:
    [`mvp_open_in_app()`](https://stevechoy.github.io/MVPapp/reference/mvp_open_in_app.md)
    opens the app with one or two simulations (and optional observed
    data) loaded;
    [`mvp_save_session()`](https://stevechoy.github.io/MVPapp/reference/mvp_open_in_app.md)
    writes them as a session file for “Load Session”.
    [`run_mvp()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
    and
    [`mvp_app()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
    gain `session_file` to open a saved session at launch.
- The random seed arguments of these functions leave the R session’s
  random number state unchanged.
- Your own models:
  [`mvp_model()`](https://stevechoy.github.io/MVPapp/reference/mvp_model.md)
  reads mrgsolve files, code saved from the app’s editor and NONMEM
  control streams (translated with ‘nonmem2mrgsolve’ when the run’s
  `.ext` file is next to them), and its error message now shows the
  compiler’s errors.
  [`mvp_translate()`](https://stevechoy.github.io/MVPapp/reference/mvp_translate.md)
  runs the app’s AI translation (translate, compile, fix) from R with an
  ‘ellmer’ chat;
  [`mvp_translation_prompt()`](https://stevechoy.github.io/MVPapp/reference/mvp_translation_prompt.md)
  gives the app’s translation and fixing prompts for any AI tool, also
  for a paper attached to an AI chat (`attachment =`) or a pasted
  description (`text =`), and, with `target = "nonmem"` or `"rxode2"`,
  the app’s NONMEM and rxode2 translation prompts;
  [`mvp_nonmem_estimates()`](https://stevechoy.github.io/MVPapp/reference/mvp_nonmem_estimates.md)
  reads a run’s final estimates
  ([\#87](https://github.com/stevechoy/MVPapp/issues/87)).
- MCP server for AI assistants:
  [`mvp_mcp_server()`](https://stevechoy.github.io/MVPapp/reference/mvp_mcp_tools.md)
  (with the ‘mcptools’ and ‘ellmer’ packages, both optional) lets an
  assistant that supports MCP (e.g. Claude Desktop, Claude Code, OpenAI
  Codex) load models (templates, mrgsolve code or files, NONMEM control
  streams and model descriptions, including a paper or NONMEM control
  stream attached to the conversation, which the assistant reads and
  translates with the app’s prompts, without an API key, and returns as
  a compiled mrgsolve `.cpp` file, or, with the `mvp_translate` tool, as
  NONMEM or rxode2 code written with the app’s prompts and checked
  before it is saved; file types follow the app’s conventions,
  e.g. `.ctl`, `.mod` and `.lst` are NONMEM and `.cpp` is mrgsolve
  code), simulate, run sensitivity analyses and NCA, compare
  simulations, report target attainment, open results in the app, and
  return plots (as images), data and reproducible bundles. Translated
  NONMEM models are compared with the run’s final estimates.
  [`mvp_mcp_tools()`](https://stevechoy.github.io/MVPapp/reference/mvp_mcp_tools.md)
  returns the tools for use with an ‘ellmer’ chat, and
  [`mvp_mcp_config()`](https://stevechoy.github.io/MVPapp/reference/mvp_mcp_config.md)
  prints (or installs) the settings for Claude Desktop and Claude Code
  ([\#85](https://github.com/stevechoy/MVPapp/issues/85)).
- `mvp_plot(points = TRUE)` also marks the sampling times on population
  plots (on the median), and the MCP `mvp_plot` tool has `points`; the
  assistant guide explains how to plot sparse or custom sampling times
  without drawing lines across unsampled gaps.
- The `mvp_exposures` MCP tool gives, per subject, the subjects’
  covariates too (e.g. to relate exposure to body weight).
- MCP tools for datasets and populations: `mvp_prepare_data`,
  `mvp_data_summary` and `mvp_population`; `mvp_plot_dataset` draws
  correlation plots and histograms; data files are read as on the app’s
  Data Input page and can be filtered (e.g. `"DOSE == 100 & CMT == 2"`;
  parsed, never evaluated as R code).
- Models from publications:
  [`mvp_fetch_paper()`](https://stevechoy.github.io/MVPapp/reference/mvp_fetch_paper.md)
  (and the `mvp_fetch_paper` MCP tool) downloads a paper and its
  supplementary files from a DOI, PubMed Central or PubMed id, or link
  (open-access papers from Europe PMC; otherwise the publisher’s PDF
  where the computer has access), unpacks them and lists the model
  files, so an assistant can load the published model and simulate it
  with the study’s dosing, patients and sampling schedule as defaults.
  Model files can now also be Word documents (`.docx`),
  e.g. supplementary NONMEM code
  ([\#88](https://github.com/stevechoy/MVPapp/issues/88)).
- No R needed: the skill (`claude-plugin/mvpapp-skill.zip`, in the open
  Agent Skills format, e.g. to upload in the Claude app) includes an
  installer that sets up R and MVPapp in an AI assistant’s code sandbox,
  also where CRAN is blocked, so users without R can run MVPapp from a
  chat ([\#86](https://github.com/stevechoy/MVPapp/issues/86)).
- Claude plugin: the GitHub repository is a Claude plugin marketplace.
  The `mvpapp` plugin adds the MCP server and the skill in one step
  (Claude app: Customize \> Plugins \> Add marketplace
  `stevechoy/MVPapp`; Claude Code:
  `claude plugin marketplace add stevechoy/MVPapp`)
  ([\#86](https://github.com/stevechoy/MVPapp/issues/86)).
- A guide for AI assistants (`system.file("ai", package = "MVPapp")`:
  `SKILL.md` and reference files for the MCP tools, the R functions and
  models from publications) explains how to turn a plain-language
  request into MVPapp’s tools and which assumptions to state. The MCP
  tool `mvp_guide` returns the parts an MCP assistant needs
  ([\#86](https://github.com/stevechoy/MVPapp/issues/86)).
- New vignettes “Scripting MVPapp”
  ([`vignette("scripting", package = "MVPapp")`](https://stevechoy.github.io/MVPapp/articles/scripting.md))
  and “Using MVPapp with AI”
  ([`vignette("using-ai", package = "MVPapp")`](https://stevechoy.github.io/MVPapp/articles/using-ai.md):
  setup for users with or without R, and example requests).

### Improvements

- Variability page: a new “Reset” button next to “Update Model” puts the
  OMEGA and SIGMA values from the model code back into the tables and
  the model ([\#44](https://github.com/stevechoy/MVPapp/issues/44)).

### Bug fixes

- The correlation plot failed with GGally 2.2.1 when no “Color by”
  column was set.
- Loading a session restored neither the parameter values nor the custom
  covariate settings on tabs that had not been opened yet; they are now
  restored.
- OMEGA/SIGMA values edited on the Variability page are no longer reset
  when a parameter is changed on the Simulation page; the model’s own
  matrices are read when the model is compiled
  ([\#44](https://github.com/stevechoy/MVPapp/issues/44)).
- A successful AI translation no longer compiles the model twice: the
  test compile and “Generate Model” now share one build
  ([`mrgsolve::mcode_cache()`](https://mrgsolve.org/docs/reference/mcode.html))
  ([\#66](https://github.com/stevechoy/MVPapp/issues/66)).
- Compiled models are unloaded when they are replaced and when a session
  ends, so a long-running server no longer reaches R’s limit on loaded
  DLLs. AI translation retries reuse one model name instead of adding a
  library per attempt
  ([\#80](https://github.com/stevechoy/MVPapp/issues/80)).
- The “Batch run results are out of date” warning now also covers
  weight-based dosing, the modelled duration/rate options, the gradient
  option and edits to the batch run table
  ([\#81](https://github.com/stevechoy/MVPapp/issues/81)).
- The dosing events kept for the reproducible bundle are stored per
  session only; the copy in package state, shared by every session of a
  hosted R process, was removed (`last_ev_df` is no longer listed in
  [`?run_mvp`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md))
  ([\#43](https://github.com/stevechoy/MVPapp/issues/43)).
- Removed outputs that had no place in the UI (`descriptive_stats` and
  the six `cfbpct_*` value boxes)
  ([\#44](https://github.com/stevechoy/MVPapp/issues/44)).
- Population simulations stay rounded to 5 significant digits (mrgsolve
  `digits = 5`) on purpose, to keep large simulations small; the
  reproducible bundle reproduces them to that precision
  ([\#44](https://github.com/stevechoy/MVPapp/issues/44), not a bug).

## MVPapp 1.0.0

CRAN release: 2026-11-13

First CRAN release.

### Breaking changes

- Only
  [`run_mvp()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md),
  [`mvp_app()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  and the `%>%` re-export are exported; the helper functions, model
  templates and UI settings are now internal. They remain available by
  name inside the app, the in-app code editors and `pw_models_path`
  scripts.
- The inactive `use_bi_styling` argument of
  [`run_mvp()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  was removed, together with the old logo files and color names.
- `nonmem2mrgsolve` is declared in Suggests via the
  `stevechoy.r-universe.dev` repository; `httr2`, `curl` and `mime`
  (only needed for AI translation) moved from Imports to Suggests.
- License is now declared as `GPL (>= 3)`.
- Plots and derived metrics (AUC, Cmax, percentiles, sensitivity and
  exposure tables) use observation records (EVID == 0) only, so a dose
  at a sampling time no longer shows as a second, post-dose point
  (e.g. at 72 h with 12 doses every 12 h). Cmax, AUC and similar metrics
  now only reflect sampled values. The downloadable simulated data and
  the reproducible bundle’s `solved_output` still contain all records,
  with dose records kept only at sampled times, and the bundle’s example
  plot shows observations only
  ([\#73](https://github.com/stevechoy/MVPapp/issues/73)).

### Improvements

- [`run_mvp()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  now opens the app in your web browser by default
  (`launch.browser = TRUE`), also from RStudio, which otherwise shows it
  in the viewer pane; pass `launch.browser = FALSE` to turn this off
- Optional company branding:
  [`run_mvp()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)/[`mvp_app()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  gain `brand_color`, `brand_text_color`, `brand_logo`, `brand_favicon`
  and `page_title` (all `NULL` by default, which keeps the standard
  look) to set the navbar/panel/table-header colour, a navbar logo, a
  favicon and the page title at launch, without editing package files
  ([\#76](https://github.com/stevechoy/MVPapp/issues/76))
- New default browser-tab icon (two concentration-time curves on the
  app’s navy); `brand_favicon` still replaces it
  ([\#76](https://github.com/stevechoy/MVPapp/issues/76))
- The browser tab title is now “Model Visualization Platform (MVP)”
  instead of showing the raw `<div>` markup
  ([\#76](https://github.com/stevechoy/MVPapp/issues/76))
- Simplified launching
  ([\#31](https://github.com/stevechoy/MVPapp/issues/31)): new exported
  [`mvp_app()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  returns the app object for deployment (an `app.R` containing
  [`MVPapp::mvp_app()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)),
  replacing `standalone_mode` in `inst/shiny/app.R`, which downloaded
  code from GitHub at every start. Launching without installation via
  [`shiny::runGitHub()`](https://rdrr.io/pkg/shiny/man/runUrl.html) now
  loads MVPapp into the app’s own environment instead of the global
  environment, checks dependencies against DESCRIPTION, and can be
  pinned to a release with `ref`. `inst/shiny/packages.R` was removed.
- Global options used by the app (`scipen`, `DT.options`,
  `shiny.maxRequestSize`) are set when the app starts and restored when
  it stops.
- [`run_mvp()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  no longer modifies the global environment or search path, and restores
  any global options it changes when the app closes. Extra arguments in
  `...` now reach the app.
- Objects previously written to the global environment for debugging
  (e.g. `llm_result`, `llm_refine`, `last_ev_df`) are now kept in
  `MVPapp:::.mvp_state`; see “Objects kept for debugging” in
  [`?run_mvp`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md).
  AI translation responses are only kept when
  `show_debugging_msg = TRUE`.
- Helper functions are split from `functions.R` into topic files.
- Fewer dependencies: ‘forcats’, ‘gridExtra’, ‘purrr’ and ‘tibble’ are
  no longer needed, and ‘GGally’ (used only for the correlation plot in
  Data Exploration) is now optional (Suggests)
  ([\#32](https://github.com/stevechoy/MVPapp/issues/32)).
- Faster app: changing the y-axis or percentiles on the Variability page
  no longer re-runs the simulation, sorting individual plots is about
  200 times faster, and tornado/spider and data plots no longer
  re-render while typing or changing options
  ([\#45](https://github.com/stevechoy/MVPapp/issues/45))
- Removed unused internal functions
  ([\#33](https://github.com/stevechoy/MVPapp/issues/33)).
- Simpler internal code with the same results
  ([\#77](https://github.com/stevechoy/MVPapp/issues/77)): exposure
  metrics share one trapezoidal AUC, the plots share helpers for
  observed data, colours, log axes and regression lines, the tornado and
  spider plots share their axis logic, and the AI-translation requests
  share one request path. Dead code and unused arguments were removed.
  Regression lines are fitted once per group instead of three times, and
  additional doses (ADDL) are written out without a row-by-row loop. A 0
  entered below a field’s legal minimum is now replaced by the minimum.

### Bugfixes

- NCA gave every subject a dose of 0 (CL/F and Vz/F of 0, CMAXD of NA)
  when CMT was the additional NCA key and doses were in another
  compartment than the observations, as with the default key for
  datasets without ATRT/DOSE columns. Doses are now looked up again
  without CMT, then by subject; a profile without any positive dose is
  flagged with a warning
  ([\#78](https://github.com/stevechoy/MVPapp/issues/78))
- A local `brand_logo` or `brand_favicon` made every file in its folder
  downloadable (e.g. `app.R` or a `.Renviron` next to it). Only a copy
  of the image is served now
  ([\#79](https://github.com/stevechoy/MVPapp/issues/79))
- Regression equations in faceted plots are formatted per panel (one
  panel’s large values no longer turn the others’ into padded scientific
  notation), and in individual plots each label sits at the top of its
  own panel ([\#83](https://github.com/stevechoy/MVPapp/issues/83))
- Data Exploration: “Quantize X-axis” computes its bins after the CMT
  filter and without dosing rows, which previously shifted the bin
  limits ([\#44](https://github.com/stevechoy/MVPapp/issues/44))
- Data Exploration: Log Y is ignored (with a note) for a box plot whose
  Y-axis is discrete, instead of failing
  ([\#44](https://github.com/stevechoy/MVPapp/issues/44))
- Individual plots with “same scale”: points at TIME 0 or DV 0 are no
  longer clipped on linear axes; values \<= 0 are left out of the axis
  range only on log axes
  ([\#44](https://github.com/stevechoy/MVPapp/issues/44))
- Summary tables (data summary, NCA and covariate summaries) no longer
  use scientific notation, and a column without values shows empty cells
  instead of Inf/-Inf
  ([\#44](https://github.com/stevechoy/MVPapp/issues/44))
- The all-individuals PDF builds and draws one page at a time, so its
  progress bar moves page by page and memory use stays low
  ([\#83](https://github.com/stevechoy/MVPapp/issues/83))
- The NCA PDF report no longer has a default file name (which would
  write to the working directory) or changes the working directory, and
  restores `options(width)` and the graphical parameters with an
  immediate [`on.exit()`](https://rdrr.io/r/base/on.exit.html) (CRAN
  policy). The tests no longer leave an `Rplots.pdf` in the package
  folder.
- NCA report failed with `ncar` \>= 0.7.2, which no longer exports its
  PDF helpers ([\#26](https://github.com/stevechoy/MVPapp/issues/26))
- Static “Show Individual Profiles” plot joined all subjects into one
  line; each model’s profiles now use that model’s color
  ([\#27](https://github.com/stevechoy/MVPapp/issues/27))
- Model 2 variability simulation failed when a covariate database was
  selected ([\#28](https://github.com/stevechoy/MVPapp/issues/28))
- Reproducible bundle downloads used the dosing events of whichever
  model was simulated last
  ([\#29](https://github.com/stevechoy/MVPapp/issues/29))
- Launching via
  [`shiny::runGitHub()`](https://rdrr.io/pkg/shiny/man/runUrl.html)
  failed unless shiny was attached
  ([\#30](https://github.com/stevechoy/MVPapp/issues/30))
- The LLM API key is no longer printed to the console during AI
  translation ([\#34](https://github.com/stevechoy/MVPapp/issues/34))
- AI translation: NONMEM to rxode2 (nonmem2rx) works again and accepts
  supporting files (`.ext`, `.phi`, `.cov`, …) alongside the control
  stream or listing file, uploads are checked against the selected
  provider’s file types, and translated code containing backslashes or
  quotes is kept intact
  ([\#35](https://github.com/stevechoy/MVPapp/issues/35))
- Typing in the password box no longer resets the model selection or
  erases edited model code; Model 2 now starts on its intended default
  model ([\#36](https://github.com/stevechoy/MVPapp/issues/36))
- Session loading: a second load via the other “Load Session” button is
  no longer ignored, and all settings are restored correctly
  ([\#37](https://github.com/stevechoy/MVPapp/issues/37))
- NCA: the geometric mean is no longer biased low when values are NA or
  zero, and subject IDs containing quotes no longer break NCA
  ([\#38](https://github.com/stevechoy/MVPapp/issues/38))
- The ‘% CFB’ value box read the Mean % CFB column
  ([\#39](https://github.com/stevechoy/MVPapp/issues/39))
- Variability: a clear message instead of duplicated subjects when too
  few database subjects match the filters, and clearing the Seed box no
  longer closes the session
  ([\#40](https://github.com/stevechoy/MVPapp/issues/40))
- Data Exploration: ‘Flag Outliers’ works with dosing rows present, text
  columns with NA no longer break plots, and ID/TIME are detected from
  `PTNO`/`ATSD` columns
  ([\#41](https://github.com/stevechoy/MVPapp/issues/41))
- Spider plots rank parameters by how much they change the metric
  ([\#42](https://github.com/stevechoy/MVPapp/issues/42))
- Saved sessions record the running MVPapp version (previously always
  0.4.5), the locked-models help text links to this repository, and Data
  Exploration plots no longer print ggplot2 messages to the console
  ([\#46](https://github.com/stevechoy/MVPapp/issues/46))
- Exposure metrics over a time window (Parameter Sensitivity Analysis,
  tornado/spider plots and Variability exposure tables) took the next
  dose’s peak when the window ended on an additional (ADDL) dose time.
  Additional doses are now simulated as separate records, so each dose
  time has its pre-dose and post-dose value; a window uses the pre-dose
  (trough) value at its end and the post-dose value at its start. Cavg
  is now AUC divided by the window length instead of the mean of the
  sampled values ([\#47](https://github.com/stevechoy/MVPapp/issues/47))
- Compiling Model 1 with an error after a model had compiled
  successfully closed the session
  ([\#48](https://github.com/stevechoy/MVPapp/issues/48))
- After loading a saved session, a dataset newly chosen with “Browse
  server files” was ignored in favour of the session’s dataset
  ([\#49](https://github.com/stevechoy/MVPapp/issues/49))
- The “batch results are out of date” warning for tornado/spider plots
  now only shows while the matching “Model N (All Parameters)” tab is
  open, instead of appearing whenever parameters are edited on the
  Simulation page
- Data Exploration plots with a log axis: the grey grid lines now sit at
  1, 2, … 9 times each power of 10, lining up with the log tick marks
  instead of at unrelated positions
- The “For Internal Use Only” watermark is now a plot layer that does
  not depend on the axis scales, so it stays on static (non-interactive)
  plots with log axes, in facets and in downloads; the interactive plots
  keep their own watermark
- “Generate All Individuals (.pdf)”: a last page with fewer subjects
  than rows x columns (e.g. 3 subjects on a 3 x 3 page) now keeps the
  panel size of the other pages, with the unused space left white,
  instead of stretching the panels over the whole page
- Individual plots with “Insert regression” showed every subject’s
  equation in every panel instead of one per panel
  ([\#50](https://github.com/stevechoy/MVPapp/issues/50))
- AI translation with an OpenAI-Compatible provider now sends
  `OPENAI_COMPATIBLE_API_KEY`; previously ellmer fell back to
  `OPENAI_API_KEY`, which could send an OpenAI key to the other provider
  ([\#51](https://github.com/stevechoy/MVPapp/issues/51))
- Variability helpers no longer fail when a model has no `$OMEGA` or
  `$SIGMA` block ([\#52](https://github.com/stevechoy/MVPapp/issues/52))
- Data Input no longer closes the session when a file has columns that
  only differ by case or a `#`/`@` prefix (e.g. `dv` and `DV`, `#ID` and
  `ID`): the first keeps its name and the others get a suffix (`DV_1`).
  De-selected columns that disappear after unticking a built-in option,
  and Data Editor code that doesn’t return a data frame, are also
  handled ([\#53](https://github.com/stevechoy/MVPapp/issues/53))
- Variability: pulling covariate distributions from a dataset without an
  `ID` column, or without a previously selected column, no longer closes
  the session. Switching patient database no longer errors while the age
  range updates, and the NHANES age slider is limited to the ages in the
  database (2-85 years)
  ([\#54](https://github.com/stevechoy/MVPapp/issues/54))
- Variability: an edited OMEGA/SIGMA matrix is always checked for
  positive semi-definiteness (also with `@correlation`, with a small
  tolerance for valid rank-deficient blocks), and a matrix mrgsolve
  refuses no longer closes the session
  ([\#55](https://github.com/stevechoy/MVPapp/issues/55))
- Variability: a single simulated subject now gets variability and
  sampled covariates, the sex ratio is exact (e.g. 7 of 10 subjects male
  at 70%), covariates the model also outputs (e.g. `$CAPTURE WT`) are no
  longer duplicated as `WT.x`/`WT.y`, and changing Model 1’s number of
  subjects no longer re-simulates Model 2
  ([\#56](https://github.com/stevechoy/MVPapp/issues/56))
- Mean % change from baseline (MEANCFBPCT) is now time-weighted, like
  Cavg, instead of the mean of the sampled values
  ([\#57](https://github.com/stevechoy/MVPapp/issues/57))
- Median lines no longer fail when the x-axis has a single value
  (e.g. trough-only data); tornado plots no longer fail when no
  parameter changes the metric; regression lines work with column names
  such as `Conc (ng/mL)`
  ([\#58](https://github.com/stevechoy/MVPapp/issues/58))
- Duration/rate syntax (`D_`/`R_`) is detected when indented, e.g. under
  `$MAIN` ([\#59](https://github.com/stevechoy/MVPapp/issues/59))
- NCA table labels: `AUCPEO` is the observed (not predicted) %
  extrapolated AUC, `AUCPEP` and MRTinf,pred (`MRTIVIFP`) are now
  labelled, and `AUCIFPD` shows its per-dose unit
  ([\#60](https://github.com/stevechoy/MVPapp/issues/60))
- AI translation: a control stream that nonmem2mrgsolve can’t parse no
  longer closes the session, and error messages show the provider’s
  message for that request only
  ([\#61](https://github.com/stevechoy/MVPapp/issues/61))
- Removed the bslib “Navigation containers expect a collection of
  `nav_panel()`” warnings printed by every
  [`mvp_app()`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  call ([\#62](https://github.com/stevechoy/MVPapp/issues/62))
- Data Exploration: `nmdata()` uses the built-in filtered data directly
  instead of an always-true `!is.null(a | b)` check, ‘Download’ of data
  and summaries no longer writes broken CSVs when a value contains a
  comma, the dosing column falls back to `AMTNM` correctly, individual
  plots ignore the unused median-line/smoother options and skip the
  regression label on log axes (where it was shown on the linear scale),
  the legend appears for medians by group, identical Model 1/Model 2
  names in the exposure boxplot no longer merge into one box, and an
  empty sort selection no longer leaves a trailing comma in panel labels
  ([\#63](https://github.com/stevechoy/MVPapp/issues/63))
- UI: swapped popover trigger/placement, wrong popover IDs and a
  leftover debug popover fixed, passwords are masked, the Apply/Cancel
  dialog button is labelled “Close”, dead code and typos removed,
  `selected =` used instead of partial matching, and the Model 2 tornado
  summary and covariate popovers use the right labels
  ([\#64](https://github.com/stevechoy/MVPapp/issues/64))
- Performance: the AutoComplete toggle registers one editor observer
  instead of one per click, the simulation plot container is no longer
  rebuilt (flicker, lost zoom) on every change, custom sampling times
  are parsed once, NCA subsetting splits the data once (2000 subjects:
  ~10 s to ~0.2 s), and axis breaks are derived from the data instead of
  `ggplot_build()`
  ([\#65](https://github.com/stevechoy/MVPapp/issues/65))
- AI translation: Reset updates the local-parse checkbox, an empty
  OpenAI-Compatible URL is rejected, the upload list accepts all
  nonmem2rx file types, a lone `.ext` is no longer sent as a binary
  file, Dify service names are shared, and the test compile is skipped
  for non-mrgsolve output
  ([\#66](https://github.com/stevechoy/MVPapp/issues/66))
- NCA/metrics: a cleared molecular weight no longer errors, PDF devices
  are opened before [`par()`](https://rdrr.io/r/graphics/par.html) (no
  stray `Rplots.pdf`) and closed on error, a warning is shown when a
  time window has no sample at its bounds (values are not interpolated),
  `na.rm` is used in summaries, and a failed bound run is no longer
  ranked as the most sensitive parameter
  ([\#67](https://github.com/stevechoy/MVPapp/issues/67))
- Variability/Sensitivity/Sessions: upper age, weight and BMI bounds are
  inclusive (CDC 0-20 y keeps 240-month subjects), Model 2 uses the same
  maximum subject count as the UI, the eigenvalue check has a tolerance,
  both models share one exposure-window time list, fallback multipliers
  agree, dosing events are kept per session rather than shared across
  users, and saved sessions restore the parameter selector and tornado
  time window ([\#68](https://github.com/stevechoy/MVPapp/issues/68))
- Templates/documentation: the mrgsolve version in the code preambles
  reflects the installed version at load time, the QE-TMDD template no
  longer gives `NaN` for `Lfrac` and labels `TVKD` in nM, the unexported
  `mrgsolve:::code()` is no longer used, and several help pages were
  corrected ([\#69](https://github.com/stevechoy/MVPapp/issues/69))
- The DESCRIPTION URL field no longer lists the DOI link (the DOI is
  cited in Description), launching no longer calls
  [`installed.packages()`](https://rdrr.io/r/utils/installed.packages.html),
  and the app restores the R random-number state (`.Random.seed`) when
  it stops, like the global options
  ([\#70](https://github.com/stevechoy/MVPapp/issues/70))
- Simulated output, plots and time-window choices are limited to the
  sampled range again: dosing records after the maximum sampling time
  (e.g. 12 doses every 12 h with a 72 h maximum) extended plots, and
  dosing times were offered as window start/end times
  ([\#71](https://github.com/stevechoy/MVPapp/issues/71))
- Creating a tornado plot no longer prints “Ignoring unknown aesthetics:
  text” to the console
  ([\#72](https://github.com/stevechoy/MVPapp/issues/72))
- Variability: percentiles, prediction intervals and “% above threshold”
  use observation records only, so they no longer blend pre- and
  post-dose values at dose times that are also sampling times
  ([\#73](https://github.com/stevechoy/MVPapp/issues/73))
- Time windows: the Start/End pickers of the NCA and tornado pages offer
  sampled times only after a change, too
  ([\#74](https://github.com/stevechoy/MVPapp/issues/74))
- Multi-user: compiled model names are unique per session and rewritten
  when a session file is loaded, so two sessions (or tabs) no longer
  delete each other’s compiled model
  ([\#74](https://github.com/stevechoy/MVPapp/issues/74))
- Sessions now also save and restore typed `$PARAM` values, applied
  OMEGA/SIGMA matrices, solver settings, `CFB_from_DV`,
  dataset-covariate options and custom covariate parameters
  ([\#74](https://github.com/stevechoy/MVPapp/issues/74))
- Model passwords are also checked on the server; % CFB, Mean % CFB and
  Nadir % CFB show “N/A” instead of `Inf` for a zero baseline;
  nonmem2mrgsolve output is escaped like AI output
  ([\#74](https://github.com/stevechoy/MVPapp/issues/74)).
  [`?run_mvp`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  documents that `authentication_code`, model passwords and AI
  translation are not a security boundary
- Smaller fixes: faceting by a non-syntactic column name, a warning when
  tornado/spider results are out of date, parameter inputs namespaced
  (`param_m1_`/`param_m2_`), repeated notifications replace each other,
  NCA dose from the first dosing record, temporary upload folders
  removed, `iterate_batch_runs()` runs outside Shiny, zero reference
  values handled in sensitivity plots, single weight/BMI matched within
  a tolerance, and `ID`/`USUBJID` reserved as covariate names
  ([\#75](https://github.com/stevechoy/MVPapp/issues/75))

### Documentation

- Help pages for the `cdc.expand`, `nhanes.filtered` and `who.expand`
  datasets describe each column (with units and `SEX` coding), how the
  data were derived, and their sources;
  [`?run_mvp`](https://stevechoy.github.io/MVPapp/reference/run_mvp.md)
  defaults and arguments are up to date
  ([\#46](https://github.com/stevechoy/MVPapp/issues/46))
- Scripts supplied via `pw_models_path` that were copied from the
  template before 1.0.0 should update the end of
  `update_model_choices()`; see
  [`vignette("supply-passwords")`](https://stevechoy.github.io/MVPapp/articles/supply-passwords.md)
  ([\#36](https://github.com/stevechoy/MVPapp/issues/36))

## MVPapp 0.4.7 (2026-10-03)

### Features

- Maximum upload dataset size (in MB) can now be set by the
  `max_dataset_size` argument, with a default value of 200
  ([\#25](https://github.com/stevechoy/MVPapp/issues/25))

### Bugfixes

- Correcting some tooltips not being displayed properly
  ([\#24](https://github.com/stevechoy/MVPapp/issues/24))

## MVPapp 0.4.6 (2026-10-01)

### Features

- Supports server-side dataset upload to be compatible in a validated
  environment ([\#22](https://github.com/stevechoy/MVPapp/issues/22))
- QoL additions to the standalone .zip bundle
  ([\#23](https://github.com/stevechoy/MVPapp/issues/23))

### Bugfixes

- Correcting a behavior where doses with infusion rates would fail to
  display properly in individual plots
  ([\#21](https://github.com/stevechoy/MVPapp/issues/21))

## MVPapp 0.4.5 (2026-09-26)

### Features

- Overhauled the Download Model button to have all relevant information
  in a standalone .zip bundle, together with a built-in R script to
  allow full reproducibility
  ([\#19](https://github.com/stevechoy/MVPapp/issues/19))

### Documentation

- AI Translation feature had its performance evaluated and documented in
  its vignette with results available on GitHub
  ([\#20](https://github.com/stevechoy/MVPapp/issues/20))

## MVPapp 0.4.4 (2026-09-19)

### Features

- Automatic Change From Baseline (CFB) derivations for uploaded datasets
  using the DV column, per ID and CMT (using the first instance of EVID
  == 0, if present)
  ([\#18](https://github.com/stevechoy/MVPapp/issues/18))
- Separating the original character-type ID column into USUBJID and a
  numeric ID column for simulation outputs to make it more NONMEM
  friendly ([\#16](https://github.com/stevechoy/MVPapp/issues/16))

### Bugfixes

- Dosing information now correctly included in all simulation outputs
  such that outputs are NONMEM-ready
  ([\#15](https://github.com/stevechoy/MVPapp/issues/15),
  [\#17](https://github.com/stevechoy/MVPapp/issues/17))

### QoL Changes

- Extra download button for demographics for easier-access directly on
  the Demographics tab in Variability page
  ([\#14](https://github.com/stevechoy/MVPapp/issues/14))
- Updated the model code for the “2 Compartment PK/PD (Indirect Effect)”
  model to be more general
- Updated default LLM model names

## MVPapp 0.4.3 (2026-08-13)

### Features

- Supporting the use of covariate distributions (or EBEs) from uploaded
  datasets in variability simulations
  ([\#13](https://github.com/stevechoy/MVPapp/issues/13))

### Bugfixes

- Fixing an issue where summary statistics with a non-numeric ID column
  are collapsed into the same subject
  ([\#12](https://github.com/stevechoy/MVPapp/issues/12))

## MVPapp 0.4.2 (2026-08-03)

### Bugfixes

- Fixed an issue where LLM model translation fails for thinking models
  ([\#11](https://github.com/stevechoy/MVPapp/issues/11))

## MVPapp 0.4.1 (2026-03-15)

### Features

- Deterministic translation from NONMEM files using nonmem2mrgsolve and
  nonmem2rx ([\#10](https://github.com/stevechoy/MVPapp/issues/10))

## MVPapp 0.4.0 (2026-03-02)

### Features

- Automatic model translation using LLMs
  ([\#4](https://github.com/stevechoy/MVPapp/issues/4))  
- Supports Saving / Loading sessions
  ([\#5](https://github.com/stevechoy/MVPapp/issues/5))

### Bugfixes

- Minor bugfixes and general performance improvements.
  ([\#3](https://github.com/stevechoy/MVPapp/issues/3))
- Plotly compatibility check with ggplot2 \>=4.0.0
  ([\#6](https://github.com/stevechoy/MVPapp/issues/6))

## MVPapp 0.3.5 (2026-02-04)

### Bugfixes

- Dosing info now displays correctly for all doses in Individual Plots
  ([\#2](https://github.com/stevechoy/MVPapp/issues/2))

## MVPapp 0.3.4 (2025-12-02)

### Features

- Covariate histograms feature in Data Exploration
  ([\#1](https://github.com/stevechoy/MVPapp/issues/1)).

## MVPapp 0.3.3 (2025-07-31)

### Features

- NHANES database updated to include 2021-2023, which brings it to
  approx. 100k real subjects available for sampling
  ([\#1](https://github.com/stevechoy/MVPapp/issues/1))
- BMI filtering support for external databases
- Supports running app directly without installation (moved a few
  uncommon dependencies to suggests instead)

### Bugfixes

- Correct typos for tooltips
- Corrected CV% for summary statistics to always report as absolute
  values
- Applying the distinct by ID built-in filter last for uploaded datasets
  ([\#47](https://github.com/stevechoy/MVPapp/issues/47))
- Corrected behavior of range filters for filtered data display when a
  scroll bar is used
  ([\#48](https://github.com/stevechoy/MVPapp/issues/48))

## MVPapp 0.3.2 (2025-06-13)

### Features

- Spider plot functionality added for batch runs
  ([\#46](https://github.com/stevechoy/MVPapp/issues/46))

## MVPapp 0.3.1 (2025-06-12)

### Bugfixes

- Weight-based dosing now correctly apply for batch runs and variability
  simulations ([\#6](https://github.com/stevechoy/MVPapp/issues/6))

## MVPapp 0.3.0 (2025-06-09)

### Features

- Implemented Batch runs (Parameter Sensitivity Analysis Page - All
  Parameters) to assess all parameters in the model with a defined
  upper/lower range in a single click
  ([\#44](https://github.com/stevechoy/MVPapp/issues/44))
  - QoL features includes fixing parameters, reset entire table,
    multiple display scales, and other graphical options

### Bugfixes

- General performance improvements for larger models with long sampling
  ([\#43](https://github.com/stevechoy/MVPapp/issues/43))
- Stability and minor UI fixes

## MVPapp 0.2.19 (2025-06-03)

### Features

- Re-worked median line bins to be based on quantiles
  ([\#37](https://github.com/stevechoy/MVPapp/issues/37),
  [\#38](https://github.com/stevechoy/MVPapp/issues/38))
- Built-in data filtering option to distinct by ID
  ([\#40](https://github.com/stevechoy/MVPapp/issues/40))
- More QoL options for NCA (safeguards and rounding)
  ([\#41](https://github.com/stevechoy/MVPapp/issues/41))
- Minor re-factoring and other QoL updates

### Bugfixes

- Prevent non-sensible parameter estimates from crashing the entire app
  ([\#42](https://github.com/stevechoy/MVPapp/issues/42))
- Bug fixes for General Plot’s box plot count labels
  ([\#39](https://github.com/stevechoy/MVPapp/issues/39))
- Better handling of NAs for Quantize X-axis option in General Plot

## MVPapp 0.2.18 (2025-04-21)

### Features

- New option for individual plots to identify outliers
  ([\#36](https://github.com/stevechoy/MVPapp/issues/36))
- New option for individual plots to sort by one or more variables
  ([\#35](https://github.com/stevechoy/MVPapp/issues/35))
- Additional tooltips for several options
- Separate plot titles for general and individual plots
- New template model (Parallel zero/first-order absorption model)

### Bugfixes

- Fixed a bug where NCA would fail if dosing rows are not excluded by
  default ([\#33](https://github.com/stevechoy/MVPapp/issues/33))
- Safeguard for simulating too many samples, with a default value of max
  20000 samples ([\#32](https://github.com/stevechoy/MVPapp/issues/32))
- NCA is now sorted by the grouping variable, followed by the dose
  column ([\#34](https://github.com/stevechoy/MVPapp/issues/34))

## MVPapp 0.2.17 (2025-03-13)

### Features

- New option to split X-axis into quantiles for Data Page General Plots
  ([\#30](https://github.com/stevechoy/MVPapp/issues/30))
- More template models (QS TMDD, MM TMDD).

### Bugfixes

- Allows age and/or weight range sliders in Variability page to be the
  same value ([\#29](https://github.com/stevechoy/MVPapp/issues/29))
- Re-worded some tooltips to improve clarity.

## MVPapp 0.2.16 (2025-03-04)

### Features

- Implement a short delay for some inputs to avoid frequent computations
  ([\#28](https://github.com/stevechoy/MVPapp/issues/28))

### Bugfixes

- Corrected code for Michaelis-Menten example
  ([\#27](https://github.com/stevechoy/MVPapp/issues/27))

## MVPapp 0.2.15 (2025-02-26)

### Features

- Filter per column in Data Page
  ([\#26](https://github.com/stevechoy/MVPapp/issues/26))

### Bugfixes

- Handle duplicated column names in an uploaded dataset
  ([\#23](https://github.com/stevechoy/MVPapp/issues/23))
- Properly display log y-axis with same scale when dosing info is
  displayed for Individual Plots
  ([\#25](https://github.com/stevechoy/MVPapp/issues/25))

### Other

- The built-in filter for removing EVID rows now uses `EVID >= 1`,
  instead of `EVID == 1 | EVID == 4`

## MVPapp 0.2.14 (2025-02-07)

### Features

- Additional tab for Variability plots to display box plots of exposures
  ([\#22](https://github.com/stevechoy/MVPapp/issues/22))

### Bugfixes

- Minor updates to some tooltips and button placements to increase
  clarity.

## MVPapp 0.2.13 (2025-02-04)

### Features

- Dosing information, scaling, and LLOQ plotting options for Individual
  Plots ([\#18](https://github.com/stevechoy/MVPapp/issues/18),
  [\#21](https://github.com/stevechoy/MVPapp/issues/21))
- More options for dataset built-in cleaning
  ([\#20](https://github.com/stevechoy/MVPapp/issues/20))

### Bugfixes

- Checking for column validity for “Color by” option in General Plots
  ([\#19](https://github.com/stevechoy/MVPapp/issues/19))

## MVPapp 0.2.12 (2025-01-06)

### Features

- Multiple facets for General Plots
  ([\#17](https://github.com/stevechoy/MVPapp/issues/17))
- Individual plots for exploring uploaded datasets
  ([\#15](https://github.com/stevechoy/MVPapp/issues/15))  
- Mean trend toggle for variability plots
  ([\#13](https://github.com/stevechoy/MVPapp/issues/13))  
- Progress bars for longer computations where a spinner graphic is not
  feasible ([\#16](https://github.com/stevechoy/MVPapp/issues/16))

### Bugfixes

- Allow “Total Doses” for each Dosing Regimen to be 0
  ([\#14](https://github.com/stevechoy/MVPapp/issues/14))

## MVPapp 0.2.11 (2024-12-04)

### Features

- Support for uploading tab-delimited .txt files on Data Upload, with
  the option to automatically create ID column.
  ([\#9](https://github.com/stevechoy/MVPapp/issues/9))  
- Uses dose column instead of manually entering dose amount for NCA.  
- Download Options now support non-interactive plots, with a dedicated
  “Download Non-Interactive Plot” button.
  ([\#11](https://github.com/stevechoy/MVPapp/issues/11))

### Bugfixes

- NCA Clearance unit corrected to be based on the supplied time unit.  
- Linear regression is center aligned for ggplots
  ([\#10](https://github.com/stevechoy/MVPapp/issues/10))

## MVPapp 0.2.10 (2024-11-28)

### Features

- Less strict requirements for Data Exploration plots to only require
  “ID” column to be present (previously would require “ID”, “DV”, and
  “TIME”).  
- Interactive plot toggle for Simulation and Data page plots.  
- Boxplot functionality for Data Exploration - Plot Output.
  ([\#7](https://github.com/stevechoy/MVPapp/issues/7))  
- Text size option for labels (affects linear regression formulae and
  boxplot counts (N=x) only).

### Bugfixes

- Fixed some typos.  
- Most selectizeInputs now sort alphabetically.

### Other

- Suggests mrgsolve v.1.5.2 to be installed.

## MVPapp 0.2.9 (2024-10-25)

### Features

- Upgraded Data Input - Plot Output tab, supporting facets, smoothers,
  and linear regression.
  ([\#5](https://github.com/stevechoy/MVPapp/issues/5))

### Bugfixes

- Fixed display error when model does not compile for PSA plots.
  ([\#2](https://github.com/stevechoy/MVPapp/issues/2))  
- Fixed wrong behavior for median lines binning.
  ([\#4](https://github.com/stevechoy/MVPapp/issues/4))  
- Consistently include dates for all downloadable items.

## MVPapp 0.2.8 (2024-10-14)

### Features

- More template models (1 CMT lag time).  
- Increasing default decimal places (3 -\> 5) for variability
  quantiles.  
- Supports \$PRED syntax. When model has \$PRED syntax, dosing amounts
  will be disabled.  
- Using recover = TRUE by default to output more helpful error messages
  when mrgsolve does not compile.

### Bugfixes

- Bugfix for WT-based dosing to propagate correctly to Parameter
  Sensitivity Analysis when WT is a parameter (Note: currently WT-based
  dosing remains unsupported in Variability simulations).

## MVPapp 0.2.7 (2024-09-30)

- GitHub release  
- Minor bugfixes and optimizations
