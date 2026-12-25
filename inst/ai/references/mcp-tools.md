# MVPapp with the MCP tools (`mvp_*`)

The tools run MVPapp in R on the user's computer. Results are kept by id (`m1` for models,
`s1` for results) for later calls. Files go to the server's output folder; give the user the
full paths the tools return.

**Older MVPapp.** These options are new in MVPapp 1.1.1: `sigma`, `model_duration` and
`model_rate` in `mvp_simulate`; the dosing options in `mvp_sensitivity` and `mvp_batch`; a new
`population` in `mvp_population`. The tools' own descriptions show what the installed MVPapp
accepts: do not pass an option they lack. Say that it needs MVPapp 1.1.1 or later (in R:
`install.packages("MVPapp")` once 1.1.1 is on CRAN, or `pak::pak("stevechoy/MVPapp")` from
GitHub), then do what the installed version allows. For example, change SIGMA by loading the
model's code with the changed `$SIGMA` block.

MVPapp 1.1.0 also gives wrong results without a message in two cases: mg/kg doses are **not**
multiplied by the weight if the model has no `WT` parameter, and observed data with `.` in `DV`
are drawn at the wrong heights. With 1.1.0, add `WT` to the model's `$PARAM` for mg/kg doses, and
replace `.` in `DV` with empty cells.

## Tools

| Tool | Does | Key arguments |
|---|---|---|
| `mvp_list_templates` | built-in model ids and descriptions | |
| `mvp_load_model` | loads a template, code or file; returns `m1`, parameters, compartments, outputs, OMEGA, SIGMA; or TRANSLATION NEEDED / DID NOT COMPILE with instructions | `template`, `code`, `model_file` (+ `ext_file`), `attachment`, `translated_from`, `params: "VC = 10, CL = 3"` |
| `mvp_translate` | translation to NONMEM or rxode2 with the app's prompts: first the instructions, then your code is checked and saved (`.ctl`, `.R`) | `target: "nonmem"` or `"rxode2"`, `attachment` or `model_file`; then `code`, `translated_from` |
| `mvp_simulate` | typical subject or population; returns `s1`, "Dosing used", "Parameters used", "Variability used", exposures | `model_id`, `doses`, `end`, `every` or `times`, `params`, `population`, `omega: "ECL = 0.09"`, `sigma: "PROP = 0.04"`, `weight_based`, `mw`, `mw_factor`, `model_duration`, `model_rate`, `seed`, `time_unit` |
| `mvp_exposures` | Cmin, Cmax, Cavg, Clast, AUC, Tmax in a time window | `result_id`, `start`, `end`, `var`, `summarise` |
| `mvp_plot` | PNG, returned as an image | `type: tornado/spider` (batch), `target`, `target_time`, `window_start`/`window_end`, `points`, `individuals`, observed data (below) |
| `mvp_compare` | several results in one plot or table | `result_ids: ["s1", "s2"]`, `names`, `type: profile/exposure/table`, `metric`, `start`, `end`, `target` |
| `mvp_target` | % of subjects above (or below) a target | `result_ids`, `target`, `at: [144, 168]` or `metric: "Cmin"` with `start`, `end`; `above: false` for below |
| `mvp_population` | a new population sampled and saved as a CSV (no simulation), or a result's population; summary statistics, optional plot | `population: {...}` (as in `mvp_simulate`) or `result_id`; `save_csv`, `plot: true` or `var: "CRCL"` |
| `mvp_sensitivity` | one parameter at several values | `param: "CL"`, `values: [1.5, 3, 6]`; dosing options as `mvp_simulate` |
| `mvp_batch` | every parameter at a lower and an upper multiple (tornado/spider) | `exclude: ["WTCL", "WTV"]`, `lower`, `upper`; `gradient: false` for a tornado only (faster) |
| `mvp_bundle` | zip of model.cpp + standalone R script (+ README) | one `result_id`; after a comparison: `result_ids`, `names` and the comparison's `var`, `start`, `end`, `target`, `at` |
| `mvp_save_data` | a result's data as CSV | `result_id` |
| `mvp_open_in_app` | opens the MVPapp app in the user's browser with a result (and a second as Model 2) | `result_id`, `result_id_2`, `data_file`; waits until the app answers (up to 30 s); on PROBLEM, pass on the details and offer `mvp_bundle` |
| `mvp_fetch_paper` | a publication's text and supplementary model files, saved and classified | `source`: DOI, PMC id, PubMed id or link (see `mvp_guide(topic = "publications")`) |
| `mvp_prepare_data` | a CSV prepared (and filtered) as the app's Data Input page; returns the new file | `data_file`, `filter` |
| `mvp_data_summary` | summary statistics of a CSV | `columns`, `filter` |
| `mvp_plot_dataset` | dataset plots | `kind: general/individual/correlation/histogram`, `x`, `y`, `color`, `filter` |
| `mvp_nca` | NCA of a CSV (one row per record) | `subject`, `time`, `conc`, `dose`, `filter` |
| `mvp_guide` | this guide | `topic: "publications"` for the publications workflow |

## Argument shapes

- **Doses** are parallel arrays, one entry per dosing row:
  `doses: {amt: [100, 50], ii: [0, 168], n: [1, 12], start: [0, 168]}` (a 100 mg loading dose,
  then 50 mg weekly x 12 from 168 h). Optional `cmt` (compartment name) and `tinf` (infusion
  duration) arrays.
- **Sampling:** `end` and `every` (a grid; time 0 included), or `times: [0.5, 1, 2, ...]` for
  custom times. Times in model time units (hours for the templates).
- **Parameters:** a string, `params: "VC = 10, CL = 3"`. Variability (variances, diagonal):
  `omega: "ECL = 0.086"` (30% CV), `sigma: "PROP = 0.04"` (20% proportional error). They apply
  to that simulation only.
- **Population:** `population: {n: 200, db: "NHANES", age_min: 18, age_max: 65, wt_min, wt_max,
  bmi_min, bmi_max, prop_male: 0.6, seed: 1234, covariates: [...], data_file, data_columns}`.
  With only `age_min` or `age_max`, the other limit is the database's own (NHANES: 2-85 years).
  `db: "None"` (default) gives variability without covariates. Custom covariates:
  `covariates: [{name: "CRCL", dist: "normal", mean: 100, sd: 20},
  {name: "JAP", dist: "binary", percent: 30}]` (also `lognormal` with `gmean`, `gsd`; `uniform`
  with `min`, `max`).
- **Dosing options** (`mvp_simulate`, `mvp_sensitivity`, `mvp_batch`; per-kg doses need a weight, from
  the population or a `WT` parameter, else the tool returns an error): `weight_based: true`
  (dose x `WT`); `mw: 150000` (dose / MW x 1e6, mg to nmol; `mw_factor` to change 1e6);
  `model_duration` / `model_rate` for an infusion duration or rate set in the model code (`D_`,
  `R_`; on by default when the code sets them).
- **Log scale:** `log_y: true` in `mvp_plot`, `mvp_compare` and `mvp_plot_dataset`.
- **Observed data** (`mvp_plot`, `mvp_compare`, `mvp_open_in_app`): `data_file` (CSV with `ID`,
  `TIME`, `DV`), `data_y`, `data_filter`, `data_cmt: [2]`, `data_median: true`, and for a typical
  subject in `mvp_plot`, `data_color: "DOSE"`, `data_median_by: "DOSE"`.
- **Filters** (datasets): text, never code: `filter: "DOSE == 100 & CMT == 2"`; also `!=`, `<`,
  `<=`, `>`, `>=`, `in` and `not in` (`"ARM in A, B"`); quote values that contain `&`, commas or
  "and" (`'ARM == "B and C"'`).

## Translating a model

1. `mvp_load_model(attachment = "Smith2021.pdf")` for a file attached to the conversation, or
   `mvp_load_model(model_file = <path>)` for a file on the user's computer. A NONMEM file with its
   `.ext` and nonmem2mrgsolve installed compiles directly; otherwise the result is
   **TRANSLATION NEEDED** with MVPapp's instructions (and the file's text, for a path).
2. Translate following those instructions, then
   `mvp_load_model(code = <the mrgsolve code only>, translated_from = <the file's path or the
   attachment's name>)`. MVPapp compiles it, saves it as `<source>_mrgsolve.cpp` in the output
   folder and, for NONMEM with an `.ext`, lists the final estimates next to your values.
3. **DID NOT COMPILE:** fix only what the errors point to, following the fixing instructions in
   the result, and call again with `code` and `translated_from`. After the allowed number of
   fixes the tool says to stop: show the user the errors and the code.

**To NONMEM or rxode2:** `mvp_translate(target = "rxode2", attachment = "Smith2021.pdf")` (or
`model_file`) returns MVPapp's instructions for that language; translate, then
`mvp_translate(target = "rxode2", code = ..., translated_from = "Smith2021.pdf")`. MVPapp checks
the code (a control stream's blocks; rxode2 code with rxode2, where installed) and saves it as
`<source>_nonmem.ctl` or `<source>_rxode2.R`. On **CHECK FAILED**, fix what it points to and
call again. MVPapp cannot simulate these: for a simulation, also load an mrgsolve translation.

## Examples

**Plain request.** "Simulate 100 mg QD for 2 weeks in 200 adults, 1-compartment oral, CL 4 L/h,
V 40 L": `mvp_list_templates`; `mvp_load_model(template = "1cmt_abs", params = "CL = 4, V = 40")`
(names checked in the result); `mvp_simulate(model_id = "m1", doses = {amt: [100], ii: [24],
n: [14]}, end = 336, every = 0.5, population = {n: 200, db: "NHANES", age_min: 18,
age_max: 65})`; `mvp_exposures(result_id = "s1", start = 312, end = 336)`; `mvp_plot`.

**The user's NONMEM model.** "Here is C:/runs/run12.ctl; 200 mg QD for 2 weeks in 500 adults,
steady-state profile": `mvp_load_model(model_file = "C:/runs/run12.ctl")` (translate if asked);
check the estimate comparison and the dosing compartment; `mvp_simulate(..., doses = {amt: [200],
ii: [24], n: [14]}, end = 336, population = {n: 500, db: "NHANES"})`;
`mvp_exposures(start = 312, end = 336)`; `mvp_plot(window_start = 312, window_end = 336)`;
offer the bundle.

**A paper attached, code only.** "[Smith2021.pdf] Give me this model as an mrgsolve .cpp":
`mvp_load_model(attachment = "Smith2021.pdf")`; read the paper and translate as instructed;
`mvp_load_model(code = ..., translated_from = "Smith2021.pdf")`; reply with the saved `.cpp`
path, the parameter values with table numbers, and what you checked. No simulation.

**Compare two regimens.** "Would 200 mg QD or 100 mg BID keep more patients above 1 mg/L at
steady state?": `mvp_simulate` twice with the same `population` (including `seed`) and `end`:
`doses = {amt: [200], ii: [24], n: [14]}` and `{amt: [100], ii: [12], n: [28]}`, `end = 336`;
`mvp_target(result_ids = ["s1", "s2"], target = 1, metric = "Cmin", start = 312, end = 336)`;
`mvp_compare(result_ids = ["s1", "s2"], names = ["200 mg QD", "100 mg BID"], target = 1,
window_start = 288, window_end = 336)`. Report both percentages; offer `mvp_open_in_app`.

## Setting up the tools (if the user asks)

MVPapp must be installed in R, with the mcptools and ellmer packages. In R,
`MVPapp::mvp_mcp_config()` prints the settings for Claude Desktop and Claude Code (full path to
`Rscript`, `--no-init-file`, the package libraries); any assistant that supports local MCP
servers can use the same command. For Claude Desktop chats: quit Claude Desktop completely (from
the system tray on Windows), run `MVPapp::mvp_mcp_config(install = TRUE, test = TRUE)` (it adds
the server and checks that it starts; with MVPapp 1.1.0, leave out `test = TRUE`), then open
Claude Desktop again. After upgrading R, run it
again. Assistants that run R on the user's computer (Claude Code, Codex) do not need the tools:
the MVPapp skill is enough.
