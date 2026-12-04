## Submission

Update of MVPapp from 1.0.0 to 1.1.0.

* New: a scripting interface (`mvp_model()`, `mvp_simulate()`, `mvp_plot()`,
  `mvp_compare()`, `mvp_target()`, `mvp_data()`, `mvp_nca()`, ...) that runs the
  app's analyses from R code, with a vignette; `mvp_open_in_app()` to open a
  scripted simulation in the app.
* New: support for AI assistants: an optional MCP server (`mvp_mcp_server()`,
  using the Suggests packages 'mcptools' and 'ellmer'), a guide for assistants in
  `inst/ai/`, the app's translation prompts for translating models to mrgsolve,
  NONMEM or rxode2 (`mvp_translation_prompt()`), and `mvp_fetch_paper()` to
  download an open-access publication and its supplementary model files; with a
  second vignette.
* Bug fixes in the app (see NEWS.md).

## Timing of this update

This update follows 1.0.0 (published 2026-11-13) after about three weeks. It fixes
problems in 1.0.0 that affect the app in normal use: on a long-running server (e.g.
Shiny Server or Posit Connect), compiled models were never unloaded, so the app
eventually reached R's limit on loaded DLLs and stopped working; the correlation
plot failed with GGally 2.2.1; and edited variability (OMEGA/SIGMA) values were
reset whenever a parameter changed. We apologise for the short interval and do not
plan another update soon.

## R CMD check results

0 errors | 0 warnings | 0 notes

* Possibly misspelled words in DESCRIPTION (Pharmacometrics, pharmacometrics,
  NCA, Choy, et, al) are correct: the name of the field, a defined acronym,
  and the reference to the paper describing the app.
* Suggests not in mainstream repositories: 'nonmem2mrgsolve', declared in
  `Additional_repositories` (https://stevechoy.r-universe.dev). It is used only
  conditionally, via `requireNamespace()`, for an optional NONMEM translation
  feature. The Suggests added in this version ('mcptools', 'jsonlite', 'rxode2')
  are on CRAN and are also used only conditionally.
* Installed size is about 4.8 MB.

## Test environments

<!-- Fill in the results of the release checks before submitting. -->

* local Windows 11, R 4.6.1
* GitHub Actions: windows, ubuntu (devel, release, oldrel-1)
* win-builder R-devel and R-release
* mac-builder R-release

## Reverse dependencies

There are no reverse dependencies.

## Other notes

* No function writes to the user's home filespace by default. `mvp_mcp_config()`
  only writes the Claude Desktop settings file when called with `install = TRUE`;
  the MCP server writes to the folder given as `output_dir` (default: a folder in
  `tempdir()`); `mvp_fetch_paper()` saves to `dir` (default: a folder in
  `tempdir()`).
* Examples that launch the app or compile a model are wrapped in
  `if (interactive())` and/or `\donttest{}`. Tests that compile an 'mrgsolve'
  model are skipped on CRAN. No tests or examples make network calls: the
  example of `mvp_fetch_paper()`, which needs internet access, is in `\dontrun{}`,
  and its tests use mocked responses. The function only contacts Europe PMC
  (www.ebi.ac.uk) or the given link when the user calls it.
* The new functions set random seeds only temporarily: the user's random number
  state is restored on exit.
* The app runs model code written by the user. `?run_mvp` ("Hosting and security")
  states that the authentication options are not a security boundary.
* Code in `run_mvp()` is adapted from the ShinyDemo package (GPL) by Jason Bryer,
  who is listed in `Authors@R` as `ctb` and `cph`.
