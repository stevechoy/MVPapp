# MVPapp with R functions

Use these when the `mvp_*` MCP tools are not connected but you can run R code.

**On the user's own computer, check `packageVersion("MVPapp")`.** 1.1.0 gives wrong results without
a message in two cases: mg/kg doses are **not** multiplied by the weight if the model has no `WT`
parameter, and observed data with `.` in `DV` are drawn at the wrong heights. Suggest updating
(`pak::pak("stevechoy/MVPapp")` until 1.1.1 is on CRAN); otherwise add `WT` to the model's
`$PARAM` for mg/kg doses, and replace `.` in `DV` with empty cells.

## Installing MVPapp in a code sandbox

If you are in a sandbox (code execution in an AI chat app) and MVPapp newer than 1.1.0 is not
installed:

1. Run `bash scripts/install_mvpapp.sh` from this skill's folder. It installs R if needed and
   MVPapp with its dependencies, also where CRAN is blocked (it uses the Ubuntu/Debian archives
   and GitHub). The first run takes 1-3 minutes (mrgsolve is compiled): tell the user once
   ("Setting up MVPapp, about 2 minutes"). A sandbox starts empty in each new conversation, so
   it runs again then: suggest keeping related requests in the same conversation. If it reports
   a version that is too old, run it with `MVPAPP_REF=dev`.
2. Without the script: `install.packages("MVPapp")` if CRAN is reachable and has 1.1.1 or
   later; otherwise apt `r-base-dev` and the `r-cran-*` packages, then `R CMD INSTALL` of
   mrgsolve, shinyAce, shinyWidgets and MVPapp cloned from GitHub (`github.com/cran/<package>`
   has CRAN's releases; MVPapp is `github.com/stevechoy/MVPapp`).
3. **If installing fails** (no network access to the archives, no compiler), stop and say so:
   MVPapp cannot run here. Suggest turning on network access for code execution in the app's
   settings (GitHub and the Ubuntu package archives are needed); in an organisation account an
   administrator may have to allow it (in Claude: Organization settings > Capabilities, where
   the default "package managers only" is enough). Or suggest installing R and MVPapp on the
   user's computer. Do not substitute your own simulation code.

In a sandbox, save files in the folder the user can download from (e.g. the outputs folder) and
give them the files. `mvp_open_in_app()` and `run_mvp()` need the user's own computer: never
call them in a sandbox or a non-interactive R session (they block).

## A simulation

```r
library(MVPapp)
mvp_templates()                                   # ids: 1cmt, 2cmt, 1cmt_abs, 2cmt_abs, ...
mod <- mvp_model("2cmt", params = list(VC = 10, CL = 3))
mvp_params(mod)                                   # names, values, units, outputs (CP, DV, ...: they
                                                  # differ by model), OMEGA and SIGMA (variances)
pop <- mvp_population(100, db = "NHANES", age = c(6, 12), seed = 1234)
sim <- mvp_simulate(mod,
  dose       = c(mvp_dose(100), mvp_dose(50, ii = 168, n = 12, start = 168)),
  times      = mvp_times(end = 13 * 168, every = 1),
  population = pop, seed = 1000, time_unit = "weeks")
sim                                               # summary with "Dosing used" and "Parameters used";
                                                  # never print sim$data
mvp_exposures(sim, "CP", start = 12 * 168, end = 13 * 168, summarise = TRUE)
p <- mvp_plot(sim, "CP")                          # median and 95% interval
ggplot2::ggsave("cp_children.png", p, width = 8, height = 5)
mvp_bundle(sim, "cp_children_bundle.zip")         # model.cpp + standalone simulation.R
```

Compiling a model needs a C++ compiler (Rtools on Windows) and takes a few seconds: reuse a
loaded model for several simulations. Do not call internal functions (`MVPapp:::...`).

## The request, in R

| Means | R |
|---|---|
| parameters | `mvp_model(..., params = list(VC = 10, CL = 3))` or `params =` in `mvp_simulate()` |
| doses | `mvp_dose(amt, ii, n, start, cmt, tinf)`; several rows with `c()` |
| a time grid / custom times | `mvp_times(end, every)` / `mvp_times(times = c(0.5, 1, 2, 144.5, ...))` |
| weight-based or molecular-weight dosing | `dose_options = mvp_dose_options(weight_based = TRUE)` / `mvp_dose_options(mw = 150000)` (also `mw_factor`) |
| infusion duration or rate set in the model (`D_`, `R_`) | `mvp_dose_options(model_duration = TRUE)` / `model_rate = TRUE` (default: on when the code sets them) |
| a population | `mvp_population(n, db = "NHANES", age = c(18, 65), wt = c(50, 120), bmi = c(18.5, 35), prop_male = 0.6, seed = )`, or `population = 100` (no database) |
| a population as a CSV (no simulation) | `pop <- mvp_population(...)`; `write.csv(pop, "population.csv", row.names = FALSE)` |
| custom covariates | `covariates = list(CRCL = mvp_covariate("normal", mean = 100, sd = 20), JAP = mvp_covariate("binary", percent = 30))` |
| covariates from a dataset | `mvp_population(n, data = d, data_columns = c("WT", "CRCL"))` |
| IIV | `omega = c(ECL = log(1 + 0.3^2))` in `mvp_simulate()` (full matrix for correlations) |
| residual error | `sigma = c(PROP = 0.2^2)` (20% proportional), `c(ADD = 0.5^2)` (additive SD 0.5) in `mvp_simulate()` |
| exposures in a window | `mvp_exposures(sim, "CP", start = 144, end = 168)` (the output: one the model has) |
| a pre-dose trough | `Clast` of `mvp_exposures(sim, "CP", start = 144, end = 168)`: the value at `end`, the trough when `end` is the next dose's time (here 168 h) |
| compare | `mvp_compare("50 mg" = s1, "100 mg" = s2)`; `type = "exposure", metric = "Cmin", start, end` or `type = "table"` |
| target attainment | `mvp_target(list("QD" = s1, "BID" = s2), target = 2, at = c(144, 168))` or `metric = "Cmin", start, end`; `above = FALSE` |
| observed data | `mvp_plot(sim, observed = d)` or `observed = mvp_observed(d, cmt = 2, color = "DOSE", median = TRUE, median_by = "DOSE", points = FALSE)` |
| a target line, a time line | `mvp_plot(sim, target = 2, target_time = 168)` |
| sparse samples | `mvp_plot(sim, window = c(144, 168), points = TRUE)` |
| a log scale | `log_y = TRUE` (also `log_x`) in `mvp_plot()`, `mvp_compare()`, `mvp_data_plot()`, `mvp_ind_plot()` |
| a dataset | `d <- mvp_data("data.csv", DOSE == 100)` (prepared as the app's Data Input page; `remove_dosing = TRUE`, `remove_blq = FALSE`, `cfb = FALSE`, `one_per_subject = TRUE` change the preparation) |
| the population | `mvp_population_summary(sim)`, `mvp_population_plot(sim)` or `(sim, "CRCL")` |
| bundle after a comparison | `mvp_bundle(list("200 mg QD" = s1, "100 mg BID" = s2), "comparison.zip", start = 144, end = 168, target = 0.5)` |
| the data | `write.csv(as.data.frame(sim), "sim.csv", row.names = FALSE)` |

Other analyses:

- `mvp_sensitivity(mod, "CL", values = c(1.5, 3, 6), dose = ..., times = ...)`, then
  `mvp_plot()` / `mvp_exposures()`.
- `b <- mvp_batch(mod, dose = ..., times = ..., exclude = c("WTCL", "WTV"))`, then
  `mvp_plot(b, type = "tornado", metric = "AUC")` or `type = "spider"` (`gradient = FALSE`: the
  bounds only, 4x fewer runs).
- `mvp_data_summary(d)`, `mvp_corr_plot(d, c("WT", "AGE"))`, `mvp_hist_plot(d, c("WT", "AGE"))`,
  `mvp_data_plot(d, x = "TIME", y = "DV", color = "DOSE", median_line = TRUE)`,
  `mvp_ind_plot(d, "TIME", "DV", dose = "AMT", file = "individuals.pdf")` (`lloq = "LLOQ"`: an
  LLOQ column as a dashed line; `highlight = "ARM", highlight_values = "B"`).
- `mvp_nca(d, subject = "ID", time = "TIME", conc = "DV", dose = "AMT", report = "nca.pdf")`
  (needs the NonCompart and ncar packages; also `route = "Infusion", dur = 1`, `down = "Log"`
  for linear-up log-down AUC, `dose_unit`, `conc_unit`, `time_unit`).
- On the user's own computer only: `mvp_open_in_app(s1, x2 = s2, observed = d)` opens the app
  with both simulations as Model 1 and Model 2; `mvp_save_session(s1, "my.rds")` writes a file
  for the app's "Load Session" button.

## Translating a model

- **An attachment, a pasted description or a file:** `p <- mvp_translation_prompt(attachment =
  "Smith2021.pdf")` (or `text = ...`, or `"run1.ctl"` for a file, which adds the file's text and,
  for NONMEM, the `.ext` final estimates). `p$system` holds the instructions and `p$user` the
  task: follow them and write the mrgsolve code.
- **Compile:** `mod <- mvp_model(code = code)`. On an error of class `mvp_compile_error`,
  `mvp_translation_prompt(code = code, error = e$details)` gives the fixing instructions; at most
  3 attempts.
- **Check:** `mvp_params(mod)`; for NONMEM, `mvp_nonmem_estimates("run1.ext")` next to it.
- **Save the code** for the user: `writeLines(code, "Smith2021_mrgsolve.cpp")` (in the
  download folder in a sandbox). It opens in MVPapp ("Upload External .cpp File") and in
  `mrgsolve::mread()`.
- **To NONMEM or rxode2:** `mvp_translation_prompt(attachment = "Smith2021.pdf", target = "rxode2")`
  (or `"nonmem"`; also with a file or `text`) gives the app's prompts for that language. Save the
  code with `writeLines(code, "Smith2021_rxode2.R")` (or `_nonmem.ctl`). Where rxode2 is installed,
  check rxode2 code with `rxode2::rxode2(eval(parse(text = code)))`. MVPapp cannot simulate
  either: for a simulation, also translate to mrgsolve.
- A user with an AI provider's API key in R can instead run
  `mod <- mvp_translate("run1.ctl", chat = ellmer::chat_anthropic())`, which does the whole loop;
  the code is in `attr(mod, "mrgsolve_code")`.
