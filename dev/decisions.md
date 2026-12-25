# MVPapp: decisions taken on purpose

Behaviour that may look odd but was chosen. Do not change it without asking the maintainer.
IDs refer to the pre-CRAN adversarial reviews (H, M, L, P numbers) and to GitHub issues.

## Direction

- **Correctness over features.** MVPapp is on CRAN. Prefer correctness, reproducibility and a
  clean `R CMD check`. New dependencies, large refactors or network calls at load or test time
  need a strong reason.
- **User convenience** (2026-12-02). API, skill and MCP choices favour the fewest steps and
  questions for the user: sensible defaults, assumptions stated rather than asked, automatic
  translation where possible, files saved where the user can find them.
- **No R needed** (2026-12-02): even a clinician without R should be able to use MVP. There are
  three routes:
  - the skill in an AI sandbox, through `install_mvpapp.sh`;
  - the skill with R on the user's computer;
  - the MCP server.

  The skill must never let an assistant substitute hand-written ODE code for MVPapp: if
  installing fails, it stops and says so.
- **Skill first, MCP as an extra** (2026-12-04; docs changed accordingly 2026-12-17):
  - **The skill is the main route.** The README and the article lead with it.
  - **The MCP server is labelled advanced.** Its scope is frozen: bug fixes only, and new tools
    only where an MCP user could not do the task otherwise.
  - **Its future is decided for 1.2, from usage:** keep it, move it to a companion package, or
    drop it. `dev/mcp-map.md` lists what removal involves.
- **The plugin holds only the skill** (2026-12-04, #93/#94). The Claude app could not start the
  plugin's MCP server (`user_config_unsupported`). The MCP server is set up with
  `mvp_mcp_config(install = TRUE, test = TRUE)`. The docs say: the skill or the plugin, not both.
- **App parity is the scope of the API.** Every main page of the app has an `mvp_*` function. Two
  things are deferred: reading an app session into R (`mvp_read_session()`) and loading
  password-gated models by name.

## The scripting API and the assistants

- **The same numbers as the app.** Every `mvp_*` function calls the app's own helpers. Seeds are
  restored afterwards (`with_preserved_seed()`). Nothing is written unless a path is given.
  Template ids live in `mvp_template_ids`; keep them in step with `model_examples_list`.
- **Option groups are objects** (`mvp_observed()`, `mvp_dose_options()`), not prefixed arguments.
  MCP tools keep flat arguments and build the objects.
- **MCP arguments avoid top-level arrays of objects**, because mcptools flattens them. Named
  values are a string (`"CL = 3, VC = 10"`); doses are an object of parallel arrays.
- **AI translation over MCP uses the calling assistant**, with the app's prompts and the compiler
  errors, not a second LLM. `mvp_translate()` is the R route, with an ellmer chat.
- **MVPapp simulates mrgsolve only.** NONMEM and rxode2 output is code for use elsewhere: it is
  checked structurally (and by rxode2 where installed), never run in MVPapp.
- **Models from publications** (2026-12-03): a link or DOI is enough. Supplementary code is
  preferred over the paper's text. Dosing, patients, duration and sampling come from the study
  design, each with its source. Papers come through Europe PMC's API, not PMC or publisher pages
  (bot checks).
- **Weight-based doses need a weight** (2026-12-21): the population's covariate, else the model's
  parameter; without either, the simulation is refused. It must never run with unscaled doses.
- **Datasets are read as on the Data Input page** everywhere: upper-case names, `ID`/`TIME`/`CMT`
  created, `TIME` and `DV` as numbers, BLQ rows removed by default, change-from-baseline columns added. MCP filters are text,
  parsed and never evaluated.
- **Open in app:** the app uses one seed for sampling and variability, so its random effects
  differ from the R run, and a note says so. Covariates sampled from a dataset are not passed on.
- **AI translation names no models.** The provider's default comes through ellmer, and can be
  overridden by an argument, the `MVPapp.model_*` option or the `MVPAPP_MODEL_*` environment
  variable. Temperature is sent only when set.

## The app's behaviour

- **Observations only** (`evid == 0`) in every plot, value box, percentile, NCA or exposure metric
  and sensitivity result. Downloads keep all records, with dose records only at sampled times.
- **An observation at the time of a dose is the pre-dose value**, for the first dose and for every
  repeated dose (`addl`), in all plots, metrics and bundles (#47; confirmed 2026-12-21). This
  matches a NONMEM dataset laid out in the usual way, with the pre-dose sample listed before the
  dose: NONMEM and mrgsolve follow the order of the records. mrgsolve's own default differs for
  `addl` doses (post-dose), so `realize_dose_records()` writes them out as records.
  Consequence, not a bug: after an IV bolus the peak at the dose time is not sampled, so Cmax and
  AUC from a coarse grid are lower than the exact values (hourly samples of a drug with a 7 h
  half-life: Cmax -10%, AUC -5%).
- **Time-weighted averages (M16):** Cavg and Mean % CFB over a window are AUC / Δt.
- **Window bounds are not interpolated (L35):** only sampled rows inside the window count; a
  bound without a sample gives a warning.
- **Missing simulated values** are not interpolated: AUC and Cavg leave out the intervals next to
  them, and a warning says that they are too small (#104).
- **Each bundle compiles its model in its own build folder** (#108), named after the model's
  checksum. All bundles call their model `model.cpp`; in a shared folder, `make` can take another
  bundle's compiled model for current, which gives the right doses with the wrong equations.
- **#44 rounding:** population runs keep mrgsolve `digits = 5` (bundles reproduce that).
- **OMEGA and SIGMA are read from the compiled model**, not on parameter changes; Reset reads
  them again.
- **"Months" = 672 h** (4 weeks), as the help text says.
- **Duplicate dataset column names:** the first is kept; the rest get a suffix.
- **Individual plots draw no regression line on log axes (L42).**
- **Data-exploration box plots** show one value per subject (`distinct(ID)`), as the tooltip says.
- **The batch-run "out of date" warning** shows only while the matching
  "Model N (All Parameters)" tab is open.
- **`run_mvp()` opens the system browser** (also in RStudio). `mvp_app()` never launches anything.
- **NCA dose lookup (M30):**
  1. Use the first positive dosing record per subject and keys.
  2. If none matches, look again without `CMT`, then by subject.
  3. Then use positive values on observation rows.
  4. No dose at all gives 0, with a warning.
- **Branding images are copied** into their own temporary folder before being served (M31).
- **The Apply/Cancel dialog button is labelled "Close" (L22).**

## Left as is (known, accepted)

- **L44:** the general data plot still draws the regression line on log axes. The fit is on the
  log scale and the labels on the linear scale.
- **M19:** median lines grouped by a variable other than "Color by" are grey, without a legend.
- **M13:** `max_tokens = 128000` is hard-coded in the LLM calls.
- **L7:** dates in default download file names are fixed when the app starts.
- **P2:** no `ctb`/`cph` entries for the code adapted from ncar, shinyBS and shinyWidgets.
  Reconsider if CRAN asks.

## Security, by decision (documented in `?run_mvp`, "Hosting and security")

- **AI-translated code is compiled and run automatically (M25).** Compiling mrgsolve code can run
  C++ on the server.
- **`authentication_code` and model passwords are not a security boundary** while the code
  editor is enabled (M26). Never describe them as one.
- **The app evaluates user code, and its server-file browser shows `~`:** by design (#43).

## Branding

- **All `brand_*` and `page_title` arguments default to `NULL`**, which keeps the default look.
- **Agreed exceptions:** the default favicon is always shown unless `brand_favicon` replaces it,
  and sub-tab links keep the theme's green.
