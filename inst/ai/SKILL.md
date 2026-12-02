---
name: mvpapp
description: Run pharmacometric simulations with the MVPapp R package (mrgsolve-based) from a plain-language request - typical-subject or population (NHANES/CDC/WHO) simulations, parameter sensitivity (single parameter, tornado/spider), exposure metrics, NCA, data plots and reproducible bundles. Use when a user asks to simulate a PK/PD model, a dosing regimen or a virtual population, or to run NCA or plot a NONMEM-style dataset, and MVPapp is installed or its MCP tools (mvp_*) are available.
---

# MVPapp: simulations from a plain-language request

MVPapp (CRAN) is an R Shiny app for pharmacometrics built on mrgsolve. Since 1.1.0 its analyses
can also be run without the app, either as **R functions** (when you can run R code) or as
**MCP tools** named `mvp_*` (when the `mvpapp` MCP server is connected). Both give the same
numbers as the app. Use the MCP tools when they are available; otherwise write and run R code.

## Workflow

1. **Pick and load a model.** List the templates (`mvp_templates()` / `mvp_list_templates`) and
   choose the closest one, or use the user's own mrgsolve code or `.cpp` file. Load it
   (`mvp_model()` / `mvp_load_model`) and **read its parameters before setting any**
   (`mvp_params()`; the MCP tool returns them). Map the user's names to the model's, e.g.
   "Vc" or "V1" -> `VC` in `2cmt`, `V` in `1cmt`; "ka" -> `KA`. Names are case-sensitive. Never
   guess a name: an unknown name is an error that lists the model's names.
2. **Translate the request** into doses, sampling times and (optionally) a population (see
   "Reading a request" below). Write down every assumption as you make it.
3. **Simulate** (`mvp_simulate()` / `mvp_simulate`), then look at the exposure summary it
   returns or ask for a time window (`mvp_exposures()`), e.g. the last dosing interval.
4. **Deliver what was asked:** plots (`mvp_plot()`), the reproducible bundle (`mvp_bundle()`),
   the data (`as.data.frame()` + `write.csv()` / `mvp_save_data`). Save files where the user can
   find them (their working directory or a folder they named), not in a temporary directory.
5. **Report** in a few lines: what was simulated (model, parameters, doses, sampling,
   population), **the assumptions you made**, the key numbers (median and a range across
   subjects, with units), and the file paths. Do not paste raw simulated rows.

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
| "100 children 6-12 years from NHANES" | `population = mvp_population(100, db = "NHANES", age = c(6, 12))` |
| "100 subjects" (no database) | `population = 100` (variability, no covariates) |
| "typical patient", "no variability" | `population = NULL` (default) |
| "IIV on CL of 30% CV" | `omega = c(ECL = log(1 + 0.3^2))` (about 0.086); check the OMEGA names with `mvp_params()` |
| "mg/kg" | `wt_based_dosing = TRUE` (dose x `WT`) |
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
```

Other analyses:

- `mvp_sensitivity(mod, "CL", values = c(1.5, 3, 6), dose = ..., times = ...)` then `mvp_plot()` /
  `mvp_exposures()`: one parameter, min/mid/max.
- `mvp_batch(mod, dose = ..., times = ..., exclude = c("WTCL", "WTV"))` then
  `mvp_plot(b, type = "tornado", metric = "AUC")` or `type = "spider"`: all parameters x0.5 / x1.5.
- `mvp_nca(data, subject = "ID", time = "TIME", conc = "DV", dose = "AMT", report = "nca.pdf")`:
  NCA of a dataset (needs the NonCompart and ncar packages).
- `mvp_data_plot(data, x = "TIME", y = "DV", color = "DOSE", median_line = TRUE)` and
  `mvp_ind_plot(data, "TIME", "DV", dose = "AMT", file = "individual_plots.pdf")`: dataset plots.
- `mvp_plot(sim, observed = obs_data, observed_y = "DV")` overlays observed data
  (columns `ID`, `TIME`, `DV`).

Compiling a model needs a C++ compiler (Rtools on Windows) and takes a few seconds; reuse a
loaded model for several simulations. Do not call internal functions (`MVPapp:::...`), and do
not start the Shiny app (`run_mvp()`) in a non-interactive session: it blocks.

## MCP tools

| Tool | Does | Notes |
|---|---|---|
| `mvp_list_templates` | template ids | |
| `mvp_load_model` | compiles; returns id `m1`, parameters, outputs | `params: "VC = 10, CL = 3"` |
| `mvp_simulate` | typical or population run; returns id `s1`, settings used, exposures | `doses` as parallel arrays: `{amt: [100, 50], ii: [0, 168], n: [1, 12], start: [0, 168]}`; `population: {n, db, age_min, age_max, ...}` |
| `mvp_sensitivity`, `mvp_batch` | sensitivity runs | `values: [1.5, 3, 6]`; `exclude: ["WTCL", "WTV"]` |
| `mvp_exposures` | metrics in a time window | |
| `mvp_plot` | PNG (returned as an image) | `type: tornado/spider` for batch results |
| `mvp_bundle`, `mvp_save_data` | zip / CSV in the server's output folder | |
| `mvp_nca`, `mvp_plot_dataset` | NCA and plots of a CSV file | |

The tool results include "Dosing used" and "Parameters used": check them against the request
before you report. Files are written to the folder set when the server was started
(`MVPapp::mvp_mcp_server(output_dir = ...)`); give the user the full paths.

## Example reply

> Simulated the 2-compartment template (CL 3 L/h, Vc 10 L; Vp 2 L and Q 1 L/h left at template
> values) in 100 NHANES children aged 6-12 years (15.9-89.8 kg), with a 100 mg IV bolus loading
> dose at time 0 and 50 mg IV bolus once weekly from week 1 for 12 doses, sampled hourly to
> week 13. Assumptions: IV bolus into the central compartment; maintenance starts one week after
> the loading dose; the template scales CL and V by (WT/70), so children have lower clearance.
> Over the last dosing interval, median AUC was 25.3 (90% range 10.8-44.9) mg*h/L and median
> Cmax 6.5 mg/L. Files: cp_children.png (plot), cp_children_bundle.zip (reproducible R code).
