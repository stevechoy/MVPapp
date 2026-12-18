# AGENTS.md

MVPapp (also called MVP, the Model Visualization Platform) is an R
package: a Shiny app for pharmacometrics built on mrgsolve, with an R
scripting API, a skill for AI assistants and an MCP server.

## Running MVP for a user

Follow the MVPapp skill, not this file:
[`inst/ai/SKILL.md`](https://stevechoy.github.io/MVPapp/inst/ai/SKILL.md)
and the reference file it names for your route
(`inst/ai/references/r-functions.md` if you can run R, `mcp-tools.md` if
MVPapp’s MCP tools `mvp_*` are connected, `publications.md` for models
from papers). If MVPapp is not installed where you run code, run
`bash claude-plugin/skills/mvpapp/scripts/install_mvpapp.sh` from the
repository root (it installs R and MVPapp, also where CRAN is blocked).
Do not write your own simulation code instead.

## Working on the package

- **Read first:** `dev/architecture.md` (how the code fits together,
  checks, gotchas) and `dev/decisions.md` (behaviour chosen on purpose:
  do not change it without asking the maintainer). Also `dev/mcp-map.md`
  for the MCP server and `dev/release.md` for CRAN releases.
- **Layout:** the app is in `inst/shiny/` and `R/` (simulation, plots,
  sessions); the scripting API in `R/api*.R`, `R/compare.R`,
  `R/sensitivity.R`, `R/variability.R`; the MCP server in `R/mcp.R`;
  fetching papers in `R/fetch.R`; AI translation in `R/llm.R`,
  `R/translate.R`.
- **The API and MCP tools call the app’s own helpers**
  (e.g. `run_single_sim()`, `exposures_table()`, the plot helpers,
  `build_repro_bundle()`), so their numbers and plots match the app.
  Keep it that way: do not reimplement a calculation the app already
  has.
- **Documentation:** roxygen2 with markdown; run `devtools::document()`
  after changing roxygen comments. Edit `README.Rmd`, not `README.md`
  (it is generated from it).
- **The skill:** `inst/ai/` is the source. After changing it, run
  `source("claude-plugin/build-skill-zip.R")` from the repository root:
  it copies the skill to `claude-plugin/skills/mvpapp/` and rebuilds
  `claude-plugin/mvpapp-skill.zip` (a test checks the copies match).
- **Tests:** testthat 3rd edition, `devtools::test()`;
  `devtools::check()` should give no errors, warnings or notes (check
  with `_R_CHECK_SUGGESTS_ONLY_=true`, as CI does: tests may only call
  packages listed in DESCRIPTION). Tests that compile models or start R
  processes use `skip_on_cran()`. `tests/testthat/test-docs-sync.R`
  checks that the setup instructions repeated across the README, the
  article “Using MVPapp with AI”, the plugin README, the skill and this
  file agree; it reads the source tree, so R CMD check skips it: run it
  with `devtools::test()`.
- **After changing the skill, the MCP tools or the agent-facing docs,**
  rerun the agent scenarios in `llm-eval/agent-scenarios/` (fresh agents
  on plain-language requests; see its README).
- **Style:** new code within 120 characters per line; shell scripts keep
  LF line endings (`.gitattributes`).
- **Changes users notice** go in `NEWS.md`, under the development
  version.
