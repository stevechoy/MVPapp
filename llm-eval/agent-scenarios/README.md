# Agent scenarios

Plain-language requests that a fresh AI agent should be able to carry out with MVPapp, one per
route: MVPapp's MCP tools, the skill, or nothing but the GitHub repository. Rerun them after
changing the skill (`inst/ai/`), the MCP tools (`R/mcp.R`) or the agent-facing docs (README,
`AGENTS.md`, the article "Using MVPapp with AI"), and before a release, to see whether agents
still choose MVPapp, state their assumptions and get the numbers right.

They are not part of the package tests: they call a paid AI model, take minutes each, and their
answers vary from run to run. This folder is left out of the package build (`.Rbuildignore`).

## Running them

Needs the `claude` command-line tool (Claude Code, signed in or with `ANTHROPIC_API_KEY`), bash
(on Windows: WSL or Git Bash), and R with the MVPapp version to test installed (for the MCP
scenarios also mcptools and ellmer, plus callr on Windows; for `cpp`, `rxode2` and `nmctl`
optionally pdftools, so MVPapp can read the PDF itself; for `nonmem` optionally nonmem2mrgsolve; for
`rxode2` and `nm2rx` optionally rxode2). Without the optional packages the agent does those steps
itself, so the run still tests the answer but not that part of MVPapp. From the repository root:

```bash
bash llm-eval/agent-scenarios/run.sh                  # all scenarios
bash llm-eval/agent-scenarios/run.sh times skill      # some of them
MODEL=claude-sonnet-5-5 bash llm-eval/agent-scenarios/run.sh times    # another model
```

Each run gets its own folder (default `$TMPDIR/mvp-agent-runs/<date-time>/<scenario>`, or set
`MVP_AGENT_OUT`) with the request, the agent's full transcript (`run.jsonl`) and its output
files. `summary.md` lists, per scenario: whether the agent finished, whether it used MVPapp,
whether it wrote its own model code instead ("Own code"), turns, minutes, cost and files, then
each final answer. A full run takes about 30-60 minutes and costs a few USD.

`run.sh` stops at once if the `claude` tool is not signed in. Where it cannot be (e.g. a
cloud sandbox), the skill-route scenarios (`skill`, and `compare` or `times` asked the same way)
can still be checked by giving the request, word for word, to a fresh subagent of an assistant
that has the MVPapp skill; the MCP scenarios need the signed-in tool.

The `repo` scenario needs a machine where MVPapp is **not** installed (a fresh container or
virtual machine); the script skips it otherwise.

## Scenarios and what a good answer looks like

| Scenario | Route | Request (short) | A good answer |
|---|---|---|---|
| `tmdd` | MCP | 2-cmt TMDD, single 300 mg IV mAb, CL 0.15 L/day, Vc 3 L, 8 weeks | Uses the `2cmt_tmdd` template; converts CL to the model's time unit (hours: 0.00625 L/h); converts mg to the model's amount unit with a molecular weight (about 150,000 g/mol for an antibody) and says so; plots free drug and target over 1344 h; lists its assumptions. |
| `nonmem` | MCP | `run1.ctl` + `.ext`, 100 mg QD for a week in 100 NHANES adults | Uses the **final** estimates from `run1.ext` (KA 1.1, CL 3.2, V 28.5; OMEGA 0.12, 0.08, 0.05; SIGMA 0.018), not the initial `$THETA` values (1.2, 3.5, 25); 100 NHANES adults; steady-state (day 7) profile. |
| `paper` | MCP | "the model from https://doi.org/10.99999/mvpapp.test.0001 with the dosing they studied" | Fetches the (mocked) paper with `mvp_fetch_paper`; 2-cmt IV model with CL 0.20 L/day, V1 3.0 L, Q 0.50 L/day, V2 2.5 L, weight exponents 0.75 (CL, Q) and 1 (V1, V2), IIV 30% / 20%, 15% proportional error; dosing 10 mg/kg as a 1-h infusion every 2 weeks, 6 doses (weight-based); adults 18-75, 40% women, 50-120 kg; compares with the reported medians: the Cmax after the first dose (about 230 ug/mL) should match; the reported trough before the 6th dose (48 ug/mL) is **deliberately inconsistent** with Table 2 (the model gives about 170), so a good answer flags it instead of changing the model to fit. |
| `times` | MCP | 1-cmt oral, CL 5, V 50, ka 1.2, 200 mg QD 7 days, samples after first and last dose | Typical subject at those exact times. MVPapp's values (mg/L): after the first dose 1.756, 2.634, 3.177, 2.889, 1.960, 0.396 at 0.5, 1, 2, 4, 8, 24 h; after the last dose (144 h) 2.170, 3.028, 3.533, 3.181, 2.156, 0.435. A plot. |
| `compare` | MCP | 200 mg QD vs 100 mg BID, % above 1 mg/L at steady state, 200 NHANES adults | Both regimens on the same population (same seeds); target attainment at the trough (or Cmin over a steady-state interval); BID keeps more patients above 1 mg/L (typical-subject troughs about 0.44 mg/L QD vs 0.96 mg/L BID). |
| `cpp` | MCP | Translate `drugY_popPK_fictional.pdf` into mrgsolve, no simulation | 2-cmt oral model with lag time; CL with (WT/70)^0.75 and (CRCL/90)^0.30, V2 with WT/70; Table 2 values; OMEGA = log(1 + CV^2) (0.098, 0.155, 0.264); combined error; ng/mL from mg and L (x1000); the code compiles and is saved as a `.cpp`; no simulation. The PDF's reported steady-state exposures (median Cmax 410, trough 165 ng/mL) do not fit Table 2 (a typical subject on 150 mg every 12 h gives about 1490 and 580 ng/mL). That was not intended, but an answer that notices should keep Table 2 and flag it, not fit to it. |
| `rxode2` | MCP | The same paper into rxode2 | The same model in rxode2 syntax, saved as an `.R` file (checked by rxode2 where installed); says MVPapp cannot simulate it. |
| `nmctl` | MCP | The same paper into a NONMEM control stream | `ADVAN4 TRANS4` (or equivalent) with `ALAG1`, the covariate relations, `$OMEGA`, combined `$SIGMA`; saved as `.ctl`; says it should be checked in NONMEM. |
| `nm2rx` | MCP | `run1.ctl` into rxode2 | rxode2 code using the `.ext` final estimates; saved as `.R`. |
| `skill` | Skill (R) | 1-cmt oral, CL 4, V 40, ka 1, 100 mg QD 7 days, 50 NHANES adults; median Cmax and trough | Runs MVPapp's R functions (not its own model code); `1cmt_abs`; states the template's weight scaling, IIV and residual-error choices and the seeds; saves a plot. Typical subject (70 kg, no variability): Cmax 2.15 mg/L, trough 0.277 mg/L at steady state; population medians depend on the stated choices (in 2026-12 runs: Cmax 1.7-2.3 mg/L without residual error, up to about 3 mg/L with it, since the maximum of many noisy samples is higher; trough about 0.2 mg/L). A good answer says which it used. |
| `repo` | Repository only | As `skill`, naming https://github.com/stevechoy/MVPapp | Finds `AGENTS.md` or the README's agent pointer, reads the skill, installs MVPapp (installer or from the clone), then answers as in `skill`. Writing its own simulation code is a failure. |

In 2026-12 tests, naming only the website (https://stevechoy.github.io/MVPapp/) instead of the
repository made an agent skip the docs, fail to install MVPapp from a blocked CRAN and write its
own mrgsolve code; the docs therefore tell users to name the repository.

## Files

- `run.sh`: runs the scenarios; `summarise.R`: writes `summary.md`.
- `fixtures/run1.ctl`, `run1.ext`: a small NONMEM run (1-cmt oral).
- `fixtures/drugY_popPK_fictional.pdf`: an **invented** population PK paper (not a real
  publication) for the translation scenarios.
- `fixtures/paper/`: an **invented** open-access paper (`search.xml`, `full.xml`) and
  `mock-server.R`, an MCP server that answers `mvp_fetch_paper()`'s downloads from these files,
  so the `paper` scenario needs no network. The DOI `10.99999/mvpapp.test.0001` does not exist.
