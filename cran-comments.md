## Submission

Update of MVPapp from 1.0.0 to 1.1.0.

* New: a scripting interface (`mvp_model()`, `mvp_simulate()`, `mvp_plot()`,
  `mvp_compare()`, `mvp_target()`, ...) that runs the app's analyses from R code,
  with a vignette; an optional MCP server for AI assistants (`mvp_mcp_server()`,
  using the Suggests packages 'mcptools' and 'ellmer'); and `mvp_open_in_app()`
  to open a scripted simulation in the app.
* Bug fixes in the app (see NEWS.md).

## R CMD check results

0 errors | 0 warnings | 0 notes

* Possibly misspelled words in DESCRIPTION (Pharmacometrics, pharmacometrics,
  NCA, Choy, et, al) are correct: the name of the field, a defined acronym,
  and the reference to the paper describing the app.
* Suggests not in mainstream repositories: 'nonmem2mrgsolve', declared in
  `Additional_repositories` (https://stevechoy.r-universe.dev). It is used only
  conditionally, via `requireNamespace()`, for an optional NONMEM translation feature.

## Test environments

<!-- Fill in the results of the release checks before submitting. -->

* local Windows 11, R 4.6.1
* GitHub Actions: windows, macOS, ubuntu (devel, release, oldrel-1)
* win-builder R-devel and R-release

## Other notes

* No function writes to the user's home filespace by default. `mvp_mcp_config()`
  only writes the Claude Desktop settings file when called with `install = TRUE`;
  the MCP server writes to the folder given as `output_dir` (default: a folder in
  `tempdir()`).
* Examples that launch the app or compile a model are wrapped in
  `if (interactive())` and/or `\donttest{}`. Tests that compile an 'mrgsolve'
  model are skipped on CRAN. No tests or examples make network calls.
* The new functions set random seeds only temporarily: the user's random number
  state is restored on exit.
* The app runs model code written by the user. `?run_mvp` ("Hosting and security")
  states that the authentication options are not a security boundary.
* Code in `run_mvp()` is adapted from the ShinyDemo package (GPL) by Jason Bryer,
  who is listed in `Authors@R` as `ctb` and `cph`.
