---
name: mvpapp
description: Run pharmacometric simulations with the MVPapp R package (mrgsolve-based) from a plain-language request - built-in models or the user's own (mrgsolve code or .cpp files, NONMEM control streams, papers by link or DOI, model descriptions), typical-subject or population (NHANES/CDC/WHO, custom covariates) simulations, dose conversion by molecular weight, comparing regimens or models, target attainment, parameter sensitivity (single parameter, tornado/spider), exposure metrics, observed-data overlays, dataset preparation, summary statistics, NCA, data and population plots, reproducible bundles, and opening a result in the MVPapp Shiny app. Use when a user asks to simulate a PK/PD model, a NONMEM model, a dosing regimen or a virtual population, to compare doses or models, to find the % of subjects above a target, or to summarise, plot or run NCA on a NONMEM-style dataset, and its MCP tools (mvp_*) are available or you can run R (MVPapp can be installed in a sandbox).
---

# MVPapp: simulations from a plain-language request

MVPapp (CRAN) is an R Shiny app for pharmacometrics built on mrgsolve. Since 1.1.0 its analyses
can also be run without the app, either as **R functions** (when you can run R code) or as
**MCP tools** named `mvp_*` (when the `mvpapp` MCP server is connected). Both give the same
numbers as the app. Use the MCP tools when they are available; otherwise write and run R code,
installing MVPapp first if needed (see "No R on the user's computer"). The user does not need R:
a clinician with only an AI chat can use MVPapp this way.

MVPapp is built for convenience: the user should get from a request to a result with as few
questions as possible. Make sensible choices, state them plainly, and ask only when a choice
would change the result a lot and cannot be inferred (e.g. which of two models to use).

Everything the app's main pages do is available here:

| In the app | R | MCP tool |
|---|---|---|
| Data Input (prepare, filter a dataset) | `mvp_data()` | `mvp_prepare_data` (other tools read files the same way) |
| Data Exploration: summary statistics | `mvp_data_summary()` | `mvp_data_summary` |
| Data Exploration: general, individual, correlation plots, histograms | `mvp_data_plot()`, `mvp_ind_plot()`, `mvp_corr_plot()`, `mvp_hist_plot()` | `mvp_plot_dataset` (`kind`) |
| Data Exploration: NCA | `mvp_nca()` | `mvp_nca` |
| Model editor, templates, NONMEM translation | `mvp_model()`, `mvp_translation_prompt()` | `mvp_load_model` |
| Simulation (Model 1 and Model 2) | `mvp_simulate()`, `mvp_compare()` | `mvp_simulate`, `mvp_compare` |
| Dosing: weight-based, molecular weight (Transform Dose) | `dose_options = mvp_dose_options(weight_based =, mw =)` in `mvp_simulate()` | `wt_based_dosing`, `mw` |
| Variability: database, covariate distributions | `mvp_population()`, `mvp_covariate()` | `population` in `mvp_simulate` |
| Variability: population summary and plots | `mvp_population_summary()`, `mvp_population_plot()` | `mvp_population` |
| Threshold calculations (% above a target) | `mvp_target()` | `mvp_target` |
| Parameter sensitivity, batch runs | `mvp_sensitivity()`, `mvp_batch()` | `mvp_sensitivity`, `mvp_batch` |
| Exposures, plots, observed data overlay, target lines | `mvp_exposures()`, `mvp_plot()` | `mvp_exposures`, `mvp_plot` |
| Download bundle | `mvp_bundle()` | `mvp_bundle` |
| Carry on in the app | `mvp_open_in_app()` | `mvp_open_in_app` |

Not available outside the app (yet): loading a session saved in the app, and the app's
password-gated models.

## No R on the user's computer

If the `mvp_*` MCP tools are not available but you can run code (a sandbox, e.g. code
execution in the Claude app), install MVPapp there and use the R functions:

1. Run the installer that comes with this skill: `bash scripts/install_mvpapp.sh` (in this
   skill's folder). It installs R if needed and MVPapp with its dependencies, also where CRAN is
   blocked (it uses the Ubuntu/Debian archives and GitHub). The first run takes 1-3 minutes
   (mrgsolve is compiled); tell the user once ("Setting up MVPapp, about 2 minutes").
   A sandbox starts empty in each new conversation, so the installer runs again then.
   If it says MVPapp is older than 1.1.0, run it with `MVPAPP_REF=dev`.
   Without the script (e.g. only this file): `install.packages("MVPapp")` if CRAN is reachable
   and has 1.1.0 or later; otherwise the same steps by hand: apt `r-base-dev` and the `r-cran-*`
   packages, then `R CMD INSTALL` of mrgsolve, shinyAce, shinyWidgets and MVPapp cloned from
   GitHub (`github.com/cran/<package>` has CRAN's releases).
2. If installing fails (no network access to package archives, no R, no compiler), **stop and
   say so**: MVPapp cannot run here. Suggest turning on network access for code execution in
   the app's settings (or asking an administrator to allow GitHub and the Ubuntu archives), or
   installing R and MVPapp on their computer. **Never write your own ODE code (e.g. Python)
   and present it as MVPapp or mrgsolve.** Offer it only as a clearly labelled alternative.
3. Then follow the Workflow below with the R functions. Save plots with `ggplot2::ggsave()` and
   data with `write.csv()` in the folder where the user can download files (e.g. the outputs
   folder of the sandbox), and give them the files; `mvp_bundle()` lets them reproduce the run
   with R later. `mvp_open_in_app()` and `run_mvp()` need the user's own computer: do not call
   them in a sandbox.
4. Files the user uploads are on the provider's servers. If the user is about to share
   patient-level data, remind them once to use de-identified data.

## Workflow

1. **Pick and load a model.** If the user gives their own model (code, a file, a NONMEM run, a
   paper), use it: see "The user's own model". Otherwise list the templates
   (`mvp_templates()` / `mvp_list_templates`) and choose the closest one. Load it
   (`mvp_model()` / `mvp_load_model`) and **read its parameters before setting any**
   (`mvp_params()`; the MCP tool returns them). Map the user's names to the model's, e.g.
   "Vc" or "V1" -> `VC` in `2cmt`, `V` in `1cmt`; "ka" -> `KA`. Names are case-sensitive. Never
   guess a name: an unknown name is an error that lists the model's names.
2. **Translate the request** into doses, sampling times and (optionally) a population (see
   "Reading a request" below). Write down every assumption as you make it.
3. **Simulate** (`mvp_simulate()` / `mvp_simulate`), then look at the exposure summary it
   returns or ask for a time window (`mvp_exposures()`), e.g. the last dosing interval.
4. **Deliver what was asked:** plots (`mvp_plot()`), comparisons (`mvp_compare()`), target
   attainment (`mvp_target()`), the reproducible bundle (`mvp_bundle()`), the data
   (`as.data.frame()` + `write.csv()` / `mvp_save_data`). Save files where the user can find
   them (their working directory or a folder they named), not in a temporary directory.
   If the user wants to explore further by hand, offer to open the result in the app
   (`mvp_open_in_app`).
5. **Report** in a few lines: what was simulated (model, parameters, doses, sampling,
   population), **the assumptions you made**, the key numbers (median and a range across
   subjects, with units), and the file paths. Do not paste raw simulated rows.

## The user's own model

| The user gives | R | MCP |
|---|---|---|
| mrgsolve code (pasted) | `mvp_model(code = code)` | `mvp_load_model(code = ...)` |
| a `.cpp` / mrgsolve file, or code saved from the MVPapp editor | `mvp_model(file = path)` | `mvp_load_model(model_file = path)` |
| a NONMEM control stream (`.ctl`, `.mod`) with its `.ext` next to it, and the nonmem2mrgsolve package installed | `mvp_model(file = "run1.ctl")` translates automatically with nonmem2mrgsolve (final estimates from the `.ext`) | `mvp_load_model(model_file = ...)`, same |
| **a link, DOI or PMC id of a publication** | `paper <- mvp_fetch_paper("10.1002/...")`, then `mvp_model(file = <model file>)` | `mvp_fetch_paper(source = ...)`, then `mvp_load_model(model_file = ...)` (see "Models from publications") |
| **a paper or model file attached to the conversation** (the most common case) | you read it; `mvp_translation_prompt(attachment = "Smith2021.pdf")` gives the instructions | `mvp_load_model(attachment = "Smith2021.pdf")` returns **TRANSLATION NEEDED** with MVPapp's instructions |
| a NONMEM model otherwise, or a paper / model description (PDF or text file) on the user's computer | you translate it (below) | `mvp_load_model(model_file = ...)` returns **TRANSLATION NEEDED** with MVPapp's instructions and the file's text |
| a model description pasted into the chat | `mvp_translation_prompt(text = ...)` | `mvp_load_model(attachment = "the description above")` |

For an attached NONMEM control stream (`.ctl`, `.mod` or `.lst`), the final estimates are in the
run's `.ext` (or `.lst`) file: if only the control stream is attached, translate it with the
initial estimates, say so, and ask for the `.ext` file to rerun. An attached `.cpp` file is
mrgsolve code already: load it as it is (`code`), without translating.

The tools run on the user's computer and cannot open a file attached to the conversation; you can.
So for an attachment, ask for the instructions with `attachment` and translate from what you
read. Prefer this over `model_file` for a PDF you can also read yourself: from a file path the
tool only passes on the PDF's text (tables come out jumbled, figures and scanned pages are lost).

**Translating with MVPapp's prompts.** Use the app's own translation prompts, which are tuned
for mrgsolve; do not improvise a different style.

- MCP: follow the instructions in the TRANSLATION NEEDED result exactly, then call
  `mvp_load_model(code = <your mrgsolve code only>, translated_from = <the file's path or the
  attachment's name>)`.
  If the result is **DID NOT COMPILE**, fix only what the compiler errors point to, following
  the fixing instructions in the result, and call again. After the allowed number of fixes the
  tool tells you to stop: then show the user the errors and the code and ask.
- R: `p <- mvp_translation_prompt("run1.ctl")` gives `p$system` (the instructions) and `p$user`
  (the task with the file and, for NONMEM, the final estimates from the `.ext`). Write the code,
  then `mvp_model(code = code)`. On an error of class `mvp_compile_error`,
  `mvp_translation_prompt(code = code, error = e$details)` gives the fixing instructions; at most
  3 attempts. A user with an AI API key can instead run `mvp_translate(file, chat =
  ellmer::chat_anthropic())`, which does the whole loop.

**Check a translation before simulating, and report it:**
- From a paper: list the parameter values you used and where they came from (e.g. "CL 4.2 L/h,
  Table 2"), the covariate effects you included or left out, and the units. Papers often report
  CV% for variability: convert it (`omega = log(1 + CV^2)`) and say so.
- For NONMEM models with an `.ext`, the result of `mvp_load_model` lists each final estimate
  and the matching mrgsolve value (in R: `MVPapp::mvp_nonmem_estimates("run1.ext")` next to
  `mvp_params(mod)`). Explain every row marked NOT FOUND (e.g. a log-scale THETA, an SD
  instead of a variance, a fixed value).
- Compartments and dosing: NONMEM doses by compartment number (`ADVAN2`: 1 = depot, 2 =
  central); dose into the matching mrgsolve compartment by name.
- Units and scaling: the NONMEM scale factor (e.g. `S2 = V/1000`) sets the concentration
  units; say which units the output is in.
- Covariates the model needs (e.g. `WT`, `AGE`, `CRCL`): check they are parameters, and give
  them through `params` or a population with those columns.
- Tell the user the model was translated, by what (nonmem2mrgsolve or you), where the
  mrgsolve code was saved (MCP saves it in the output folder), and what you checked.

## Models from publications

When the user gives a link, a DOI or a PubMed (Central) id for a published model:

1. **Get it**: `mvp_fetch_paper(source)` (MCP: `mvp_fetch_paper`). It downloads the paper's text and
   its supplementary files (open-access papers via Europe PMC; otherwise the publisher's PDF if the
   user's computer has access), unpacks them and lists the model files. Do not try to read
   publisher or PubMed Central pages yourself first: they usually block automated access.
2. **Pick the model**: prefer model code from the supplement (a NONMEM control stream with its
   `.ext`, or mrgsolve code) over a description in the paper; NONMEM code in a Word file is
   translated like an attachment. If there are several models (base and final, adults and
   children), use the final model and say which file or table you used. With only the paper
   text, translate the final model from it (parameter table, equations, covariate effects).
3. **Take the defaults from the study design** (the Methods), unless the user said otherwise, and
   say where each came from (e.g. "Methods, Study design"; "Table 1"):
   - **Dosing**: the regimen(s) studied: dose, route, infusion duration, interval, number of doses
     or cycles, loading doses, weight-based dosing (`mvp_dose_options(weight_based = TRUE)`; MCP: `wt_based_dosing`). With several dose levels,
     use the one the user named, else the recommended or highest one, or compare them
     (`mvp_compare`); say which.
   - **Patients**: match the study population: healthy volunteers or patients, age and weight
     ranges (the closest database: NHANES adults or children, CDC/WHO children), the share of
     women, and covariates the model uses, from the demographics table (e.g. creatinine clearance
     mean and SD as `mvp_covariate("normal", ...)`; a median and range as a lognormal or uniform
     approximation: say so). Number of subjects: the study's, or 500 for smooth intervals.
   - **Duration**: the study's treatment duration, or until steady state if longer.
   - **Sampling**: if the paper gives a PK sampling schedule (e.g. "pre-dose, 0.5, 1, 2, 4, 8 and
     24 h on days 1 and 14"; trough samples at visits), use it to choose the times that matter:
     simulate a dense grid over those periods for the profiles and exposure metrics (e.g. every
     0.5 h, or about a twentieth of the dosing interval), and use the study's exact times
     (`mvp_times(times = ...)`, see "Sparse or custom sampling times") when the user wants
     results comparable with the study, e.g. concentrations or targets at the study's visits.
     Without a schedule, use a dense grid over the dosing period. Report the study's schedule.
4. **Check against the paper**: typical values and units (mg vs nmol, L vs mL, hours vs days),
   covariate reference values (e.g. 70 kg), and, if the paper reports exposures (Cmax, AUC,
   trough, half-life) for a regimen, compare your simulation with them and report the comparison.
5. **If it fails** (paywalled, blocked, no supplementary files found): say what was found and ask
   the user for the PDF and supplementary files (attach them or give their location). In a code
   sandbox without access to `www.ebi.ac.uk` (Europe PMC), the user can allow it in the app's
   settings or attach the files.

## Reading a request

| User says | Use |
|---|---|
| "2 compartment", "two-compartment IV" | template `2cmt` (central `CENT` + peripheral) |
| oral / "with absorption", "ka" | a template with an absorption compartment, e.g. `1cmt_abs`, `2cmt_abs` |
| "Vc 10 L, CL 3 L/h" | `params = list(VC = 10, CL = 3)` (MCP: `"VC = 10, CL = 3"`) |
| QD / BID / QW / Q2W / Q3W / Q4W | `ii` = 24 / 12 / 168 / 336 / 504 / 672 h |
| "50 mg QW for 12 weeks" | `mvp_dose(50, ii = 168, n = 12)`: 12 doses |
| "loading dose of 100 mg, followed by 50 mg QW" | `c(mvp_dose(100), mvp_dose(50, ii = 168, n = 12, start = 168))`: first maintenance dose one interval after the loading dose |
| "sampling every hour" | `mvp_times(end = ..., every = 1)`; end = last dose + one dosing interval unless told otherwise |
| "samples at 0.5, 1, 2, 4, 8 and 24 h after the first and last dose" | `mvp_times(times = c(0.5, 1, 2, 4, 8, 24, 144.5, 145, ...))`: times after a dose plus that dose's time (MCP: `times: [...]`); time 0 is added |
| "100 children 6-12 years from NHANES" | `population = mvp_population(100, db = "NHANES", age = c(6, 12))` |
| "100 subjects" (no database) | `population = 100` (variability, no covariates) |
| "CrCL normally distributed, mean 100, SD 20" | `covariates = list(CRCL = mvp_covariate("normal", mean = 100, sd = 20))` in `mvp_population()` (MCP: `covariates: [{name: "CRCL", dist: "normal", mean: 100, sd: 20}]`) |
| "30% Japanese" | `JAP = mvp_covariate("binary", percent = 30)` (values 1 and 0) |
| "use the covariates of my dataset" | `mvp_population(n, data = d, data_columns = c("WT", "CRCL"))` (MCP: `data_file`, `data_columns`) |
| "compare 50 mg and 100 mg", "Model 1 vs Model 2" | one simulation each, then `mvp_compare("50 mg" = s1, "100 mg" = s2)` |
| "% of patients with trough above 2 mg/L" | `mvp_target(sim, target = 2, at = <trough times>)` or `metric = "Cmin"` with a window |
| "give me the bundle" after a comparison | one bundle for all compared simulations: `mvp_bundle(list("200 mg QD" = s1, "100 mg BID" = s2), file, start = ..., end = ..., target = ...)` (MCP: `mvp_bundle(result_ids, names, ...)`) with the same names and settings as the comparison |
| "overlay my data" | `mvp_plot(sim, observed = d)` or `observed = mvp_observed(d, ...)` for options (MCP: `data_file`) |
| "only the plasma data", "colour by dose", "with the median" | `mvp_observed(d, cmt = 2, color = "DOSE", median = TRUE)` (MCP: `data_cmt`, `data_color`, `data_median`) |
| "only the 100 mg arm" (a dataset) | `mvp_data(d, DOSE == 100)` (MCP: `filter: "DOSE == 100"`) |
| "dose in mg, model in nmol, MW 150 kDa" | `dose_options = mvp_dose_options(mw = 150000)` (dose / MW x 1e6; `mw_factor` to change the factor; MCP: `mw`) |
| "what does the population look like?" | `mvp_population_summary(sim)`, `mvp_population_plot(sim)` (MCP: `mvp_population`) |
| "typical patient", "no variability" | `population = NULL` (default) |
| "IIV on CL of 30% CV" | `omega = c(ECL = log(1 + 0.3^2))` (about 0.086); check the OMEGA names with `mvp_params()` |
| "mg/kg" | `dose_options = mvp_dose_options(weight_based = TRUE)` (dose x `WT`; MCP: `wt_based_dosing`) |
| infusion over 1 h | `tinf = 1` |

Times are in the model's time units (hours for all templates). `time_unit = "days"` or
`"weeks"` only changes the x axis of plots and the `TIMEADJ` column.

## Assumptions to state (do not make them silently)

- **Dosing compartment / route.** `cmt` defaults to the model's first compartment: the depot for
  absorption templates (oral), the central compartment otherwise (IV bolus). Say which.
- **When maintenance starts** relative to a loading dose, and how many doses "for 12 weeks" means.
- **Parameters left at template values** (e.g. `VP`, `Q` when only CL and Vc were given): list them
  with their values.
- **Covariate effects in the templates.** Most PK templates scale clearance and volumes by
  `(WT/70)^exponent`. With a database population each subject's `WT` replaces the parameter, so
  children get lower clearance and volumes than the typical 70 kg adult. Say so, and offer to
  remove the effect (`params = list(WTCL = 0, WTV = 0)`) if the user meant fixed values.
- **Variability.** Population runs use the template's OMEGA (between-subject) and SIGMA
  (residual error). Proportional/additive residual error can give tiny negative concentrations
  after washout; that is the model, not a bug. Typical-subject runs have no variability.
- **Age range.** Ages are compared in months: `age = c(6, 12)` includes children up to exactly
  12.0 years; use `c(6, 13)` for "up to their 13th birthday" if that is meant.
- **Seeds.** Results are reproducible with the given `seed` (sampling) and `seed` (variability).
- **Comparisons.** Use the same population (same `mvp_population()` object or settings and seeds)
  and the same sampling times for every simulation you compare, so only the dose or model differs.
- **Target attainment.** Counts are strictly above (or below) the target, as in the app. Times
  in `at` must be sampling times; a trough is the sample just before the next dose (e.g. 168
  for QD dosing from 0, last dose at 144).
- **Sparse or custom sampling times.** Exposure metrics use only the sampled times (as in the
  app), so with sparse samples Cmax can be missed and AUC is rough: say so. Plots join samples
  with straight lines, also across long unsampled gaps (e.g. days 2-6), which draws a profile
  that was never simulated. So plot each sampled period on its own (`window`, MCP
  `window_start`/`window_end`) with the samples shown (`points = TRUE`, MCP `points: true`), or say that the lines
  across the gap are not simulated. If the user asks for a trough after a dose period, add a
  pre-dose sample (e.g. 144 h before a dose at 144 h) and suggest it if they gave their own
  times.
- **Datasets** are read as on the app's Data Input page: upper-case column names, `ID`/`TIME`/`CMT`
  created if missing (e.g. from `USUBJID`, `TAFD`), **BLQ rows removed**, change from baseline
  columns added. Say so when it matters (e.g. NCA without BLQ samples). Use the upper-case names.
- **Molecular weight.** With `mw`, every dose (and the bundle, and the app session) is converted;
  report both the given dose and the converted amount ("Dosing used" shows the converted one).
- **Custom covariates** are drawn independently of each other and of the database covariates
  (no correlation with WT or AGE). Say so if it matters (e.g. CrCL and age).

## Size and speed

Rows = subjects x sampling times (100 x 2,185 hourly samples = 218,500 rows, about 5 s). Above a
few million rows, sample less often (e.g. every 2-4 h, or denser only around the last
interval) and say so. Population outputs are rounded to 5 significant digits on purpose (keeps
large simulations small); the bundle's script reproduces them to that precision.

## R functions

```r
library(MVPapp)
mvp_templates()                                   # ids: 1cmt, 2cmt, 2cmt_abs, ...
mod <- mvp_model("2cmt", params = list(VC = 10, CL = 3))
mvp_params(mod)                                   # names, values, units, outputs, OMEGA, SIGMA
pop <- mvp_population(100, db = "NHANES", age = c(6, 12), seed = 1000)
sim <- mvp_simulate(mod,
  dose       = c(mvp_dose(100), mvp_dose(50, ii = 168, n = 12, start = 168)),
  times      = mvp_times(end = 13 * 168, every = 1),
  population = pop, time_unit = "weeks")
sim                                               # short summary; never print sim$data
mvp_exposures(sim, "CP", start = 12 * 168, end = 13 * 168, summarise = TRUE)
p <- mvp_plot(sim, "CP")                          # median and 95% interval
ggplot2::ggsave("cp_children.png", p, width = 8, height = 5)
mvp_bundle(sim, "cp_children_bundle.zip")         # model.cpp + standalone simulation.R
# after a comparison: one bundle, a folder per simulation and compare.R that redraws the comparison
# mvp_bundle(list("200 mg QD" = s1, "100 mg BID" = s2), "comparison.zip", start = 144, end = 168, target = 0.5)
```

Other analyses:

- `mvp_sensitivity(mod, "CL", values = c(1.5, 3, 6), dose = ..., times = ...)` then `mvp_plot()` /
  `mvp_exposures()`: one parameter, min/mid/max.
- `mvp_batch(mod, dose = ..., times = ..., exclude = c("WTCL", "WTV"))` then
  `mvp_plot(b, type = "tornado", metric = "AUC")` or `type = "spider"`: all parameters x0.5 / x1.5,
  with 3 values in between for spider plots (`gradient = FALSE`: bounds only, 4x fewer runs).
- `d <- mvp_data("my_data.csv", DOSE == 100)`: a dataset prepared as in the app, filtered.
- `mvp_data_summary(d)`, `mvp_corr_plot(d, c("WT", "AGE", "CRCL"))`, `mvp_hist_plot(d, c("WT",
  "AGE"))`: summary statistics, correlation plot and histograms (one row per subject).
- `mvp_nca(d, subject = "ID", time = "TIME", conc = "DV", dose = "AMT", report = "nca.pdf")`:
  NCA of a dataset (needs the NonCompart and ncar packages).
- `mvp_data_plot(d, x = "TIME", y = "DV", color = "DOSE", median_line = TRUE)` and
  `mvp_ind_plot(d, "TIME", "DV", dose = "AMT", file = "individual_plots.pdf")`: dataset plots.
- `mvp_population_summary(pop)` and `mvp_population_plot(pop)` (or `pop, "CRCL"`): the sampled
  population, as the Variability page; `pop` can also be a population simulation.
- `mvp_simulate(mod, dose = mvp_dose(10), dose_options = mvp_dose_options(mw = 150000))`: doses in
  mg converted to nmol (`weight_based = TRUE` for doses per kg; also in `mvp_sensitivity()`, `mvp_batch()`).
- `mvp_plot(sim, observed = mvp_observed(d, y = "DV", cmt = 2, median = TRUE), target = 2,
  target_time = 168)` overlays observed data (columns `ID`, `TIME`, `DV`) with its
  median, and draws dashed lines at the target and at a time.
- `mvp_compare("50 mg" = s1, "100 mg" = s2)`: profiles in one plot; `type = "exposure",
  metric = "Cmin", start = ..., end = ...` for box plots; `type = "table"` for numbers.
- `mvp_target(list("50 mg" = s1, "100 mg" = s2), target = 2, at = c(144, 168))`: % of subjects
  above 2 at those times; `metric = "Cmin", start = 144, end = 168` for a metric.
- `mvp_open_in_app(s1, x2 = s2, observed = obs_data)`: opens the app with both simulations
  loaded as Model 1 and Model 2 (interactive sessions only). `mvp_save_session(s1, "my.rds")`
  writes a file for the app's "Load Session" button instead.

Compiling a model needs a C++ compiler (Rtools on Windows) and takes a few seconds; reuse a
loaded model for several simulations. Do not call internal functions (`MVPapp:::...`), and do
not start the Shiny app (`run_mvp()`, `mvp_open_in_app()`) in a non-interactive session: it
blocks. The MCP tool `mvp_open_in_app` starts it in a separate process and does not block.

## MCP tools

| Tool | Does | Notes |
|---|---|---|
| `mvp_list_templates` | template ids | |
| `mvp_load_model` | template, `code` or `model_file`; returns id `m1`, parameters, outputs (or TRANSLATION NEEDED / DID NOT COMPILE with instructions) | `params: "VC = 10, CL = 3"`; `translated_from` for your translation |
| `mvp_simulate` | typical or population run; returns id `s1`, settings used, exposures | `doses` as parallel arrays: `{amt: [100, 50], ii: [0, 168], n: [1, 12], start: [0, 168]}`; `population: {n, db, age_min, age_max, ...}`; `mw` |
| `mvp_population` | summary statistics of a result's population; `plot: true` or `var: "CRCL"` adds a plot | |
| `mvp_sensitivity`, `mvp_batch` | sensitivity runs | `values: [1.5, 3, 6]`; `exclude: ["WTCL", "WTV"]`; batch `gradient: false` for a tornado plot only (faster) |
| `mvp_exposures` | metrics in a time window | |
| `mvp_plot` | PNG (returned as an image) | `type: tornado/spider` for batch results; `target`, `target_time`; `data_file` overlays observed data (`data_filter`, `data_cmt`, `data_color`, `data_median`) |
| `mvp_compare` | several results in one plot or table | `result_ids: ["s1", "s2"]`, `names: ["50 mg", "100 mg"]`, `type: profile/exposure/table` |
| `mvp_target` | % of subjects above/below a target | `at: [144, 168]` or `metric: "Cmin"` with `start`, `end`; several `result_ids` side by side |
| `mvp_open_in_app` | opens the app in the user's browser with a result (and a second as Model 2) | needs the user's desktop; tell them it takes a few seconds |
| `mvp_fetch_paper` | a publication's text and supplementary model files, saved and classified | `source`: DOI, PMC id, PubMed id, or link; then `mvp_load_model(model_file = ...)` |
| `mvp_guide` | this guide | read it once if you have not seen it |
| `mvp_bundle`, `mvp_save_data` | zip / CSV in the server's output folder | after a comparison: one bundle with `result_ids`, `names` and the comparison's `var`, `start`, `end`, `target`, `at` |
| `mvp_prepare_data` | prepares (and filters) a CSV as the app's Data Input page; returns the new file and its columns | `filter: "DOSE == 100 & CMT == 2"` (also `in`, `not in`, `!=`, `<`, ...) |
| `mvp_data_summary` | summary statistics of a CSV file | `columns`, `filter` |
| `mvp_nca`, `mvp_plot_dataset` | NCA and plots of a CSV file | `kind: general/individual/correlation/histogram`; `filter` |

The tool results include "Dosing used" and "Parameters used": check them against the request
before you report. Files are written to the folder set when the server was started
(`MVPapp::mvp_mcp_server(output_dir = ...)`); give the user the full paths.

**Setting up the tools** (if the user asks): the easiest way is the MVPapp plugin, which adds
the MCP server and this guide together. In Claude: Customize > Plugins > Add > Add marketplace,
enter `stevechoy/MVPapp`, then install `mvpapp`. In Claude Code: `claude plugin marketplace add
stevechoy/MVPapp` then `claude plugin install mvpapp@mvpapp`. Either way MVPapp must be
installed in R. `MVPapp::mvp_mcp_config()` prints the settings for a manual setup (and the full
path to `Rscript`, needed on Windows).

## Example: a model from a publication link

> "Simulate the model from https://doi.org/10.1002/psp4.12345 with the dosing they studied."

1. `mvp_fetch_paper(source = "https://doi.org/10.1002/psp4.12345")`: say what was found (e.g. a
   NONMEM control stream and its .ext in the supplement, and the paper text).
2. `mvp_load_model(model_file = <the control stream>, ext_file = <its .ext>)` (or translate the
   final model from the paper text).
3. From the Methods: the studied regimen (e.g. 10 mg/kg IV over 1 h every 2 weeks for 12 weeks),
   the population (e.g. adults 18-75 y, 40% women), and the sampling schedule. Simulate with a
   dense grid over the study period; give results at the study's sampling times if useful.
4. Report: the model used (file or table), each default and where it came from, and a comparison
   with exposures reported in the paper.

## Example: a paper attached to the conversation

> [Smith2021_popPK.pdf attached] "Simulate 100 mg QD for 2 weeks in 200 adults with this model."

1. `mvp_load_model(attachment = "Smith2021_popPK.pdf")`, then read the paper and translate the
   final model as instructed; `mvp_load_model(code = ..., translated_from = "Smith2021_popPK.pdf")`.
2. Tell the user which values you took from the paper (with table numbers) before or with the results.
3. `mvp_simulate` with `doses = {amt: [100], ii: [24], n: [14]}`, `end = 336`,
   `population = {n: 200, db: "NHANES", age_min: 18, age_max: 65}`, then `mvp_plot`.

## Example: the user's NONMEM model

> "Here is my final model C:/runs/run12.ctl. Simulate 200 mg QD for 2 weeks in 500 adults
> from NHANES and show me the steady-state profile."

1. `mvp_load_model(model_file = "C:/runs/run12.ctl")`. With `run12.ext` next to it and
   nonmem2mrgsolve installed, the model compiles directly; otherwise translate it as
   instructed and call again with `code` and `translated_from`.
2. Check the estimate comparison, the compartments (dose into the depot for an oral model)
   and the units, then `mvp_simulate` with `doses = {amt: [200], ii: [24], n: [14]}`,
   `end = 336`, `population = {n: 500, db: "NHANES"}`.
3. `mvp_exposures` over the last interval (`start = 312, end = 336`), `mvp_plot` with
   `window_start = 312, window_end = 336` (shows that interval), and offer the bundle.

## Example: compare two regimens

> "Would 200 mg QD or 100 mg BID keep more patients above 1 mg/L at steady state?"

1. One population for both: `mvp_simulate` twice with the same `population` (including `seed`)
   and the same `end` / `every`, e.g. 14 days: `doses = {amt: [200], ii: [24], n: [14]}` and
   `{amt: [100], ii: [12], n: [28]}`, `end = 336`.
2. `mvp_target(result_ids = ["s1", "s2"], target = 1, metric = "Cmin", start = 312, end = 336)`
   (the % above 1 mg/L over the last day), and `mvp_compare(result_ids = ["s1", "s2"],
   names = ["200 mg QD", "100 mg BID"], target = 1, window_start = 288, window_end = 336)`.
3. Report both percentages, the plot path, and offer `mvp_open_in_app` with s1 and s2.

## Example reply

> Simulated the 2-compartment template (CL 3 L/h, Vc 10 L; Vp 2 L and Q 1 L/h left at template
> values) in 100 NHANES children aged 6-12 years (15.9-89.8 kg), with a 100 mg IV bolus loading
> dose at time 0 and 50 mg IV bolus once weekly from week 1 for 12 doses, sampled hourly to
> week 13. Assumptions: IV bolus into the central compartment; maintenance starts one week after
> the loading dose; the template scales CL and V by (WT/70), so children have lower clearance.
> Over the last dosing interval, median AUC was 25.3 (90% range 10.8-44.9) mg*h/L and median
> Cmax 6.5 mg/L. Files: cp_children.png (plot), cp_children_bundle.zip (reproducible R code).
