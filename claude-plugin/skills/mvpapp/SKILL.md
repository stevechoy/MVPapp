---
name: mvpapp
description: Run pharmacometric (PK/PD) simulations with the MVPapp R package (also called MVP, the Model Visualization Platform; mrgsolve-based) from a plain-language request, and translate models from papers, NONMEM runs or descriptions into mrgsolve (.cpp), NONMEM or rxode2 code. Covers built-in or the user's own models, typical-subject and virtual-population runs (NHANES/CDC/WHO, custom covariates), dosing regimens, regimen or model comparisons, target attainment, sensitivity analyses, exposure metrics, observed-data overlays, NCA and plots of NONMEM-style datasets, and reproducible bundles. Use when the user mentions MVPapp or MVP in a modelling or simulation context, or asks for any of these, and MVPapp's MCP tools (mvp_*) are connected or you can run R.
---

# MVPapp

MVPapp (on CRAN) is an R Shiny app for pharmacometrics built on mrgsolve. Users call it
**MVPapp or MVP** (Model Visualization Platform) interchangeably: "use MVP to simulate ..." means
MVPapp. Its analyses also run without the app, in one of two ways, with the same numbers as the
app:

- **MCP tools** named `mvp_*` (the `mvpapp` MCP server is connected): read
  `references/mcp-tools.md` (the `mvp_guide` tool returns it together with this file).
- **R functions** (you can run R code, e.g. a code sandbox, where you may need to install
  MVPapp first): read `references/r-functions.md`.

Prefer the MCP tools when both are available. For a paper given as a link, DOI or PubMed id,
also read `references/publications.md` (MCP: `mvp_guide(topic = "publications")`). The user does not need R or any coding: a clinician with
only an AI chat can use MVPapp this way.

## Rules

1. **Every number comes from MVPapp.** Never write your own ODE or simulation code (e.g. in
   Python) and present it as MVPapp or mrgsolve. If MVPapp cannot run, stop and say why.
2. **Few questions.** Make sensible choices and state them. Ask only when a choice would change
   the result a lot and cannot be inferred (e.g. which of two models to use).
3. **Read a model's parameters before setting any.** Map the user's names to the model's ("Vc"
   or "V1" -> `VC`; "ka" -> `KA`). Names are case-sensitive; never guess one.
4. **Check before reporting.** Each simulation reports "Dosing used" and "Parameters used" (in R:
   print it): compare them with the request.
5. **Report briefly:** what was simulated (model, parameters, doses, sampling, population), the
   assumptions you made (below), the key numbers with units (median and a range across
   subjects), and the files. Never paste raw simulated rows.
6. **Files:** save them where the user can get them and give their full paths (in a sandbox,
   the folder the user can download from).
7. **Patient data:** if the user is about to share patient-level data with a cloud assistant,
   remind them once to use de-identified data.

## Workflow

1. **Model.** The user's own model (code, file, NONMEM run, paper, description): see "Your own
   model". Otherwise list the templates and pick the closest one.
2. **Load it and read its parameters**, outputs and compartments.
3. **Turn the request into** doses, sampling times and, optionally, a population ("Reading a
   request"). Note each assumption as you make it.
4. **Simulate**, then read the exposures, e.g. over the last dosing interval.
5. **Deliver what was asked:** plots, a comparison, target attainment, the data, a reproducible
   bundle. If the user wants to explore by hand, offer to open the result in the app (only on
   the user's own computer, never from a sandbox).
6. **Report** (rule 5).

## Your own model

| The user gives | Do |
|---|---|
| mrgsolve code, or a `.cpp` file | Load it as it is: no translation. |
| a NONMEM control stream with its `.ext` next to it | Load the file. With the nonmem2mrgsolve package installed it is translated automatically (final estimates from the `.ext`); otherwise you translate it. |
| **a paper or model file attached to the conversation** (the most common case) | Get MVPapp's translation instructions for the attachment, translate from what you read, and load your code. The tools cannot open attachments; you can. |
| a file on the user's computer (PDF, Word, text, NONMEM without `.ext`) | Load the file: MVPapp returns its translation instructions with the file's text. For a PDF you can also read yourself, prefer the attachment route (tables and figures survive). |
| a description pasted in the chat | As an attachment. |
| a link, DOI or PubMed id | `references/publications.md` |

**Translating.** Follow MVPapp's translation instructions exactly: they are the app's own
prompts, tuned for mrgsolve. Then load your code, naming the source it came from (so MVPapp
checks it against NONMEM estimates and saves it as a `.cpp`). If it does not compile, fix only
what the compiler errors point to and load again; when MVPapp says to stop, show the user the
errors and the code.

**Check a translation before using it, and report what you checked:**
- Parameter values and where each came from ("CL 4.2 L/h, Table 2"); covariate effects included
  or left out; units. Variability reported as CV%: `omega = log(1 + CV^2)`; say so.
- NONMEM with `.ext`: MVPapp lists each final estimate next to the mrgsolve value; explain every
  row marked NOT FOUND (a log-scale THETA, an SD instead of a variance, a fixed value).
- Dosing compartment: NONMEM doses by number (`ADVAN2`: 1 = depot, 2 = central); dose into the
  matching mrgsolve compartment by name.
- Scaling (e.g. `S2 = V/1000`) sets the concentration units: say which.
- Covariates the model needs (`WT`, `CRCL`, ...) must come from parameters or the population.

**When the user wants the model code (a `.cpp` file), not a simulation:** stop once the code
compiles. Give the `.cpp` file (MVPapp saves translated code as `<source>_mrgsolve.cpp`), the
parameter values with their sources, what you checked, and say that it compiled in MVPapp and
can be opened in MVPapp ("Upload External .cpp File") or with `mrgsolve::mread()`. Offer a
simulation, but do not run one unasked. If the code never compiles, still give it, clearly
marked as not compiling, with the errors.

**When the user wants NONMEM or rxode2 code:** translate with MVPapp's instructions for that
language (the app's own NONMEM and rxode2 prompts; see the reference for your route) and give
the user the file (`.ctl` or `.R`) with the parameter values and their sources. MVPapp checks a
control stream for the blocks it needs and has rxode2 check rxode2 code where it is installed,
but it simulates only mrgsolve models: to simulate, translate the same source to mrgsolve too,
and say that the NONMEM or rxode2 code should be checked in NONMEM or rxode2.

## Reading a request

| User says | Means |
|---|---|
| "two-compartment IV" / "oral", "with absorption" | template `2cmt` / one with an absorption compartment (`1cmt_abs`, `2cmt_abs`) |
| "Vc 10 L, CL 3 L/h" | parameters `VC = 10`, `CL = 3` (after checking the names) |
| QD / BID / QW / Q2W / Q3W / Q4W | dosing interval 24 / 12 / 168 / 336 / 504 / 672 h |
| "50 mg QW for 12 weeks" | 12 doses of 50 mg, 168 h apart |
| "loading dose of 100 mg, then 50 mg QW" | 100 mg at 0; maintenance from one interval later (168 h) |
| "infusion over 1 h" | infusion duration 1 h |
| "mg/kg" | weight-based dosing (dose x `WT`). Models without `WT` (e.g. TMDD) need a population with weights; for a typical subject, multiply the dose yourself (e.g. by 70 kg) and say so |
| "dose in mg, model in nmol, MW 150 kDa" | molecular-weight conversion: dose / 150000 x 1e6 |
| "sampling every hour" | a time grid every 1 h, to the last dose + one interval unless told |
| "samples at 0.5, 1, 2, 4, 8 and 24 h after the first and last dose" | custom times: those offsets plus each dose's time (time 0 is added) |
| "typical patient", "no variability" | no population |
| "100 subjects" | a population with variability, no covariate database |
| "100 children 6-12 years" | NHANES, ages 6-12 |
| "200 adults" | NHANES with its default ages (18-65, as the app); say so |
| "CrCL normal, mean 100, SD 20"; "30% Japanese" | custom covariates: normal; binary 30% (values 1/0) |
| "use the covariates of my dataset" | sample covariates from the dataset's columns |
| "IIV on CL of 30% CV" | OMEGA for CL = log(1 + 0.3^2) = 0.086 (check the OMEGA names) |
| "proportional residual error of 20%", "additive error SD 0.5" | SIGMA for the proportional error = 0.2^2 = 0.04; additive = 0.5^2 = 0.25 (check the SIGMA names and how the model uses them) |
| "make 500 virtual adults and save them as a CSV" | a population on its own, saved as a CSV (no simulation needed) |
| "compare 50 mg and 100 mg", "Model 1 vs Model 2" | one simulation each, then compare them with names |
| "% of patients with trough above 2 mg/L" | target attainment at the trough times, or Cmin over a window |
| "on a log scale" | log y axis (plots, comparisons, dataset plots) |
| "the infusion duration is in the model" (`D_` or `R_` in the code) | infusion duration or rate set in the model code (the app's Transform Dose option); on by default when the code sets them |
| "overlay my data" (only plasma, colour by dose, with the median) | observed data, with its options (compartment, colour, median) |
| "only the 100 mg arm" (a dataset) | filter `DOSE == 100` |
| "what does the population look like?" | population summary and plot |
| "translate this model/paper to mrgsolve", "give me the .cpp" | translation only (above) |
| "translate it to NONMEM / rxode2", "give me a control stream" | translation to that language (above) |
| "give me the code / bundle" after a simulation or a comparison | the reproducible bundle (one for all compared simulations) |

Times are in the model's time units (hours for all templates); a time-unit option only rescales
plot axes.

## Assumptions to state

Never make these silently:

- **Route and compartment.** Doses go into the model's first compartment unless told: the depot
  for absorption templates (oral), the central compartment otherwise (IV bolus).
- **Regimen.** When maintenance starts after a loading dose; how many doses "for 12 weeks" means.
- **Parameters left at template values** (e.g. `VP`, `Q`): list them with their values.
- **Weight effects.** Most PK templates scale clearance and volumes by `(WT/70)^exponent`; in a
  database population each subject's `WT` is used, so children get lower clearance. Offer to
  switch it off (`WTCL = 0`, `WTV = 0`) if fixed values were meant.
- **Variability.** Populations use the model's OMEGA (between-subject) and SIGMA (residual), both
  variances;
  residual error can give tiny negative concentrations after washout. Typical subjects have none.
  Changed OMEGA or SIGMA values apply to that simulation only: give them again in follow-up runs.
- **Ages** are compared in months: ages 6-12 include children up to exactly 12.0 years.
- **Seeds.** Give the population seed (which subjects) and the simulation seed (variability) so
  the run can be reproduced.
- **Comparisons** use the same population (same seeds) and sampling times for every simulation,
  so only the dose or model differs.
- **Targets** count subjects strictly above (or below) the target, as the app. A trough is the
  sample just before a dose (e.g. 168 h for daily doses from 0 to 144 h); times must be sampled.
  Cmin over a window is the lowest sample in it, which residual error can put below the
  pre-dose trough: say which one you report, and do not call Cmin "the trough".
- **Sparse or custom sampling.** Exposure metrics use only sampled times: Cmax can be missed and
  AUC is rough. Plot lines join samples across unsampled gaps, drawing a profile never simulated:
  plot each sampled period on its own with the samples shown as points, or say so.
- **Datasets** are read as on the app's Data Input page: upper-case column names, `ID`/`TIME`/
  `CMT` created if missing, BLQ rows removed, change-from-baseline columns added.
- **Molecular weight.** Report the given dose and the converted amount ("Dosing used" shows the
  converted one).
- **Custom covariates** are independent of each other and of the database (no correlation with
  `WT` or `AGE`).

## Size and speed

Rows = subjects x sampling times (100 subjects x 2,185 hourly times: about 5 s). Above a few
million rows, sample less often or only densely around the interval of interest, and say so.
Population outputs are rounded to 5 significant digits on purpose; the bundle reproduces them.

## Example reply

> Simulated the 2-compartment template (CL 3 L/h, Vc 10 L; Vp 2 L and Q 1 L/h left at template
> values) in 100 NHANES children aged 6-12 years (15.9-89.8 kg), with a 100 mg IV bolus loading
> dose at time 0 and 50 mg IV bolus once weekly from week 1 for 12 doses, sampled hourly to
> week 13. Assumptions: IV bolus into the central compartment; maintenance starts one week after
> the loading dose; the template scales CL and V by (WT/70), so children have lower clearance.
> Over the last dosing interval, median AUC was 25.3 (90% range 10.8-44.9) mg*h/L and median
> Cmax 6.5 mg/L. Files: cp_children.png (plot), cp_children_bundle.zip (reproducible R code).
