# Set up MVPapp's MCP server in Claude

Gives the settings that connect Claude Desktop or Claude Code to
MVPapp's MCP server, with the full path of this computer's `Rscript`,
can add them to Claude Desktop's configuration file for you, and can
test them.

## Usage

``` r
mvp_mcp_config(
  output_dir = NULL,
  install = FALSE,
  config_file = NULL,
  test = FALSE
)
```

## Arguments

- output_dir:

  Folder for the files the tools write (plots, data, bundles). Default:
  `MVP-outputs` in your home folder (on Windows, the user folder, e.g.
  `C:/Users/you/MVP-outputs`, not Documents). Written as a full path;
  created when the server writes its first file.

- install:

  If `TRUE`, add (or update) the `mvpapp` server in Claude Desktop's
  configuration file, keeping its other settings (the previous file is
  kept with `.bak` added to its name). Quit Claude Desktop completely
  before, and open it again afterwards: while it runs, it can overwrite
  the file. Needs the 'jsonlite' package.

- config_file:

  Claude Desktop's configuration file (default: its usual place on
  Windows and macOS; on Windows the first that exists of
  `%LOCALAPPDATA%/Claude-Data/*/`, the Microsoft Store package's folder
  and `%APPDATA%/Claude/`).

- test:

  If `TRUE`, start the server as Claude would (same command and
  settings, in a new R process), check that it answers and that it can
  compile a model. Reports success, or what went wrong, e.g. a missing
  package or no working C++ compiler. Takes up to a minute.

## Value

Invisibly, a list with `rscript`, `args`, `env` (environment variables
for the server), `desktop_json` (the `mcpServers` entry for Claude
Desktop), `claude_code` (the command for Claude Code), `config_file`
and, with `test = TRUE`, `test` (`TRUE` if the server answered). The
settings are also printed.

## Details

The server is started with `Rscript --no-init-file`, so that anything
your `.Rprofile` prints cannot break the connection, and with `R_LIBS`
set to this session's package libraries, so that it finds MVPapp and the
'mcptools' and 'ellmer' packages even where they were set up by
`.Rprofile`, RStudio or renv.

For Claude Desktop chats, quit Claude Desktop completely (from the
system tray on Windows, Claude \> Quit on macOS), run
`mvp_mcp_config(install = TRUE, test = TRUE)` and open Claude Desktop
again. If Claude Desktop reads another settings file (Edit config in its
Settings \> Desktop app \> Extensions, or Settings \> Developer in some
versions, shows it), give that file as `config_file`. For Claude Code,
run the printed `claude mcp add` command in a terminal. The path to
`Rscript` can include R's version (on Windows, and with Homebrew on
macOS): after upgrading R, run this function again.

With `install = TRUE`, the settings file is first copied to a new backup
next to it (`.bak`, then `.bak2`, ...). A file that is not valid JSON is
left as it is, with an error.

Assistants that run R code on your computer (Claude Code, Cowork, Codex)
do not need the server: the MVPapp skill is enough (see
[`vignette("using-ai")`](https://stevechoy.github.io/MVPapp/articles/using-ai.md)).

## See also

[`mvp_mcp_server()`](https://stevechoy.github.io/MVPapp/reference/mvp_mcp_tools.md)

## Examples

``` r
cfg <- mvp_mcp_config()
#> Rscript on this computer:
#>   /opt/R/4.6.2/lib/R/bin/Rscript
#> Output folder:
#>   /home/runner/MVP-outputs
#> 
#> Claude Desktop (claude_desktop_config.json):
#> {
#>   "mcpServers": {
#>     "mvpapp": {
#>       "command": "/opt/R/4.6.2/lib/R/bin/Rscript",
#>       "args": ["--no-init-file", "-e", "MVPapp::mvp_mcp_server(output_dir = '/home/runner/MVP-outputs')"],
#>       "env": {"R_LIBS": "/home/runner/work/_temp/Library"}
#>     }
#>   }
#> }
#> 
#> Claude Code (in a terminal):
#>   claude mcp add mvpapp -e R_LIBS="/home/runner/work/_temp/Library" -- "/opt/R/4.6.2/lib/R/bin/Rscript" --no-init-file -e "MVPapp::mvp_mcp_server(output_dir = '/home/runner/MVP-outputs')"
if (FALSE) { # \dontrun{
mvp_mcp_config(install = TRUE, test = TRUE)   # with Claude Desktop closed
} # }
```
