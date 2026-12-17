# MVPapp plugin for Claude

This folder is a Claude plugin holding the MVPapp skill: the assistant guide
(`skills/mvpapp/SKILL.md` and its `references/`) and the installer
(`skills/mvpapp/scripts/install_mvpapp.sh`). It is listed in the marketplace
file at the top of the repository (`.claude-plugin/marketplace.json`). Since
1.1.1 it holds no MCP server: for Claude Desktop chats, set up MVPapp's MCP
server with `MVPapp::mvp_mcp_config(install = TRUE)` in R.

**Install the skill or the plugin, not both** (two copies with the same
description can make the assistant read an outdated one):

- Claude app, no R needed: upload `mvpapp-skill.zip` in Customize > Skills >
  + > Create skill > Upload a skill (newer versions of Claude: Plugins > Add >
  Upload plugin), with code execution turned on in Settings > Capabilities.
  Claude then installs MVPapp in its code sandbox (R from apt, mrgsolve and a
  few others built from GitHub's CRAN mirror; about 2 minutes) and runs the R
  functions there. This is the route for computers without R, e.g. company
  laptops.
- Or the plugin, from the marketplace: in the Claude app, Customize > Plugins >
  Add > Add marketplace (newer versions: Plugins > Add > Add marketplace), enter
  `stevechoy/MVPapp`, then add the MVPapp plugin; in Claude Code,
  `claude plugin marketplace add stevechoy/MVPapp`, then
  `claude plugin install mvpapp@mvpapp`. In Claude Code, the assistant runs
  MVPapp in R on your computer (MVPapp 1.1.0 or later and a C++ compiler,
  Rtools on Windows).

**Updating**: delete an uploaded skill before uploading the new ZIP; for the
plugin, refresh the marketplace (Update next to it on the Plugins page, or
remove it and add `stevechoy/MVPapp` again; in Claude Code,
`claude plugin marketplace update mvpapp`, then
`claude plugin update mvpapp@mvpapp`). See "Updating to a new version" in the
article "Using MVPapp with AI".

**Sites the skill needs** (for an organisation's network allowlist): see
"If your organisation manages the app" in the article "Using MVPapp with AI".

**No install usage (prompt-only)**: in an AI chat app that can run code with
internet access, you can also start a conversation by pasting this paragraph
before your request:

```text
Use MVP (the MVPapp R package) for this. First set it up: run "git clone --depth 1 https://github.com/stevechoy/MVPapp",
then "bash MVPapp/claude-plugin/skills/mvpapp/scripts/install_mvpapp.sh", and read
MVPapp/claude-plugin/skills/mvpapp/SKILL.md and the reference files it points to, and follow them.
```

Or name the GitHub repository in your request ("Use MVPapp from
github.com/stevechoy/MVPapp to ..."): the assistant then finds these
instructions in the repository itself. A link to the MVPapp website or
"MVPapp" alone is not enough: the assistant may try to install MVPapp from
CRAN, and where CRAN is blocked, simulate with its own code instead of MVPapp.

Setup for users, and example requests: the article "Using MVPapp with AI"
(`vignette("using-ai", package = "MVPapp")`).

**Keep in sync**: `skills/mvpapp/` must hold exact copies of every file in
`inst/ai/` (`SKILL.md` and `references/`; a test checks this), and
`mvpapp-skill.zip` must match `skills/mvpapp/`. After changing `inst/ai/` or the
scripts, run `source("claude-plugin/build-skill-zip.R")` from the repository
root: it copies the files and rebuilds the ZIP. The setup instructions repeated
in the README, the article "Using MVPapp with AI", this file, the skill and
`AGENTS.md` are checked against each other by `tests/testthat/test-docs-sync.R`.
