# The MCP server: a map

**What it is.** A second way for an AI assistant to use MVPapp. In the main route, the skill,
the assistant runs MVPapp's R functions itself. Here, it calls 20 fixed tools instead. It is
for assistants that cannot run code on the user's computer (Claude Desktop chats) and for
setups that want only fixed tools. **Status:** frozen since 2026-12-04 (bug fixes only).
Whether to keep it, move it to a companion package or drop it is decided for 1.2, based on use.

**Rule:** the tools never calculate anything themselves. Each one calls the same public R
function a user would (`mvp_simulate()`, `mvp_plot()`, ...), which calls the app's own code.

## How a request flows

```
Claude Desktop  --starts once-->  Rscript --no-init-file -e "MVPapp::mvp_mcp_server(...)"
  (command written into Claude Desktop's settings by mvp_mcp_config(install = TRUE))

mvp_mcp_server()                                   R/mcp.R
  1. mcp_server_session()   Windows-safe settings (see workaround 2)
  2. helper_start()         Windows only: a second R session (see workaround 1)
  3. mcptools::mcp_server(mvp_mcp_tools(...))   reads Claude's messages on stdin, forever

Claude: "call mvp_simulate with {model: ..., doses: ...}"
  -> tool in mvp_mcp_tools()     turns flat arguments into R objects
                                 (mcp_doses(), mcp_named_values(), mcp_population(), ...)
  -> mvp_simulate(...)           the public R API (R/api.R), same as for users
  -> app helpers                 run_single_sim(), exposures_table(), plot helpers, ...
  <- result kept under an id ("s1") so later tools can use it (state$results)
  <- answer as text (mcp_lines(), mcp_table()) and/or a plot image
```

## Where things are in `R/mcp.R` (about 1,570 lines)

| Lines (approx.) | What |
|---|---|
| 1-175 | Argument helpers: flat tool arguments -> R objects; tables, settings and text for answers |
| 176-276 | Help page for `mvp_mcp_tools()` / `mvp_mcp_server()` |
| 277-1230 | `mvp_mcp_tools()`: the result store, then the 20 tools (`ellmer::tool()`, one block each) |
| 1231-1300 | `guide_text()`, `mvp_mcp_server()`, `mcp_server_session()`, the Windows helper (`helper_start()`, `in_helper()`) |
| 1300-1545 | `mvp_mcp_config()`: Rscript path, R libraries, Claude Desktop's settings file, self-test |
| 1549- | `claude_desktop_config_path()`: where Claude Desktop keeps its settings (3 places on Windows) |

## The Windows workarounds (all #95)

**One cause.** mcptools reads Claude's messages from stdin in a background thread. On
Windows, a read on a pipe makes everything else that touches the same pipe wait, in the
same process or in a child that inherited it. macOS and Linux don't do this, so none of
these problems appear there.

| Symptom | Fix | Where |
|---|---|---|
| Compiling a model never finished | Compile in a helper R session started before the server reads stdin; load the result with `mrgsolve::loadso()`. The rxode2 check runs there too. | `helper_start()`, `in_helper()` in `R/mcp.R`; `compile_model_code()` and the rxode2 check in `R/translate.R` |
| Any cli message hung (e.g. a log-scale warning) when Claude Code was started from RStudio's terminal | Unset the RStudio variables and fix cli's width, so cli never asks whether stdin is a console | `mcp_server_session()` |
| "Open in app" started an app that hung | Start the app with its input connected to nothing (`NUL`) and its output in a log; wait until it answers | `mvp_open_in_app(background = TRUE)` in `R/app_session.R` |

`in_helper(fun, args)` runs `fun` in the helper if there is one. Otherwise, on macOS, Linux and
in normal R sessions, it just calls `fun` here. `fun` must be self-contained.

## Setup: `mvp_mcp_config()`

1. **Find what the server needs.** It finds `Rscript` and the R libraries, which go in as
   `R_LIBS` so the server finds MVPapp without `.Rprofile`.
2. **Print the settings.** It prints Claude Desktop's settings and the Claude Code command.
3. **`install = TRUE`.** It merges the server into Claude Desktop's settings file and keeps the
   previous one as `.bak`, `.bak2`, ... A file that is not valid JSON is left alone, with an error.
4. **`test = TRUE`.** It starts the server as Claude Desktop would, with processx, then sends
   `initialize`, `tools/list` and a `tools/call` that compiles a model, and reports OK or what
   went wrong.

## What only MCP needs

- **Packages (Suggests):** mcptools; callr (the Windows helper); processx (the self-test);
  jsonlite (writing the settings file). ellmer is also used by the app's AI translation, so it
  stays either way.
- **Tests:** `tests/testthat/test-mcp.R`, and the #95 tests in `test-fixes-1-1-1.R`.
- **Docs:**
  - the MCP setup in `vignettes/using-ai.Rmd`, and the bullet for other assistants in the README;
  - `inst/ai/references/mcp-tools.md` and its plugin copy;
  - `mvp_guide`.
- **Exports:** `mvp_mcp_server()`, `mvp_mcp_tools()` and `mvp_mcp_config()`, also listed in
  `_pkgdown.yml`.

**To remove it (or move it to its own package):**

1. **Delete the MCP files:** `R/mcp.R`, `test-mcp.R` and the #95 tests.
2. **Replace the helper calls:** the 3 `in_helper()` calls become direct calls. Keep the app's
   `NUL` input; it's harmless.
3. **Clean up the rest:**
   - drop the 3 exports and the pkgdown entries;
   - take mcptools, callr, processx and jsonlite out of Suggests;
   - remove the MCP parts of the docs and the skill. The skill's R route does not use MCP.

One thing outside MCP uses `R/mcp.R`: `print()` of a simulation calls `mcp_settings_text()` and
`mcp_table()`, so move those two (to `R/api.R`) first. Nothing else in MVPapp depends on the MCP server.
