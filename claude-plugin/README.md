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

**No R on your computer (Claude app)**: upload `mvpapp-skill.zip` in Customize >
Skills > + > Create skill > Upload a skill, with code execution turned on in
Settings > Capabilities. Claude then installs MVPapp in its code sandbox with
`skills/mvpapp/scripts/install_mvpapp.sh` (R from apt, mrgsolve and a few
others built from GitHub's CRAN mirror; about 2 minutes) and runs the R
functions there.

Setup for users, and example requests: the article "Calling MVPapp using AI"
(`vignette("using-ai", package = "MVPapp")`).

**Keep in sync**: `skills/mvpapp/SKILL.md` must be identical to
`inst/ai/SKILL.md`, and `mvpapp-skill.zip` must match `skills/mvpapp/` (tests
check both). After changing either, run `source("claude-plugin/build-skill-zip.R")`
from the repository root.
