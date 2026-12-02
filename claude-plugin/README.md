# MVPapp plugin for Claude

This folder is a Claude plugin: the MVPapp MCP server plus the assistant guide
(`skills/mvpapp/SKILL.md`). It is listed in the marketplace file at the top of
the repository (`.claude-plugin/marketplace.json`).

**Install**

- Claude (web or desktop): Customize > Plugins > Add > Add marketplace, enter
  `stevechoy/MVPapp`, then add the MVPapp plugin.
- Claude Code: `claude plugin marketplace add stevechoy/MVPapp`, then
  `claude plugin install mvpapp@mvpapp`.

**Needs** R with the MVPapp package (`install.packages("MVPapp")`, version
1.1.0 or later) and a C++ compiler (Rtools on Windows). When asked, give the
path of `Rscript` (run `MVPapp::mvp_mcp_config()` in R to see it) and a folder
for the files MVPapp writes.

**Keep in sync**: `skills/mvpapp/SKILL.md` must be identical to
`inst/ai/SKILL.md` (a test checks this).
