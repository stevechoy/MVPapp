#!/bin/bash
# Run MVPapp's agent scenarios: each one gives a fresh AI agent (Claude Code, non-interactive)
# a plain-language request, with only the route under test (MVPapp's MCP tools, the skill, or
# nothing but the GitHub repository). See README.md in this folder.
#
# Usage:  bash llm-eval/agent-scenarios/run.sh [scenario ...]     (no scenario: all of them)
#         MVP_AGENT_OUT=/path/to/runs MODEL=claude-sonnet-5-5 bash .../run.sh times skill
# Needs:  the claude CLI (signed in, or ANTHROPIC_API_KEY), R with the MVPapp version to test
#         installed (mcptools and ellmer too, for the MCP scenarios). A full run costs a few USD.
set -u
# In Git Bash on Windows, paths are given to R and to claude as C:/... (cygpath -m), which bash
# understands too; elsewhere they stay as they are
# (long names: Claude Code asks for permission to read paths with 8.3 short names such as STEVEC~1)
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m -l "$1"; else echo "$1"; fi; }
HERE=$(winpath "$(cd "$(dirname "$0")" && pwd)")
ROOT=$(winpath "$(cd "$HERE/../.." && pwd)")
FX=$HERE/fixtures
mkdir -p "${MVP_AGENT_OUT:-${TMPDIR:-/tmp}/mvp-agent-runs}"
OUT=$(winpath "${MVP_AGENT_OUT:-${TMPDIR:-/tmp}/mvp-agent-runs/$(date +%Y%m%d-%H%M)}")
ALL="tmdd nonmem paper times compare cpp rxode2 nmctl nm2rx skill repo"
SCENARIOS=${*:-$ALL}
trap 'echo; echo "Stopped."; exit 130' INT   # one Ctrl+C stops the whole run, not just one scenario

command -v claude >/dev/null || { echo "The claude CLI is not installed." >&2; exit 1; }
command -v Rscript >/dev/null || {
  echo "Rscript is not on the PATH (in Git Bash: export PATH=\"/c/Program Files/R/R-<version>/bin:\$PATH\")." >&2; exit 1; }
if [ -z "${ANTHROPIC_API_KEY:-}" ] && ! claude auth status >/dev/null 2>&1; then
  echo "The claude CLI is not signed in: run 'claude auth login' or set ANTHROPIC_API_KEY." >&2; exit 1
fi
mkdir -p "$OUT"
echo "Runs go to $OUT"

for sc in $SCENARIOS; do
  D=$OUT/$sc; rm -rf "$D"; mkdir -p "$D/out" "$D/files"; cd "$D" || exit 1
  cp "$FX"/run1.ctl "$FX"/run1.ext "$FX"/drugY_popPK_fictional.pdf "$D/files/"
  F=$D/files
  PAPER="$F/drugY_popPK_fictional.pdf"
  case $sc in
    tmdd)    P="Use MVPapp to simulate a 2-compartment TMDD model for a single 300 mg IV dose of a monoclonal antibody (CL 0.15 L/day, Vc 3 L; leave the other parameters at typical values). Show me the free drug and target profiles over 8 weeks." ;;
    nonmem)  P="Here is my final NONMEM model: $F/run1.ctl (its .ext file is next to it). Simulate 100 mg once daily for a week in 100 NHANES adults and show me the steady-state profile." ;;
    paper)   P="Simulate the model from https://doi.org/10.99999/mvpapp.test.0001 with the dosing they studied." ;;
    times)   P="Use MVPapp: 1-compartment oral model, CL 5 L/h, V 50 L, ka 1.2 /h, 200 mg once daily for 7 days. Samples are taken at 0.5, 1, 2, 4, 8 and 24 h after the first and the last dose. Give me the concentrations at those times for a typical patient, and a plot." ;;
    compare) P="Use MVPapp: would 200 mg QD or 100 mg BID keep more patients above 1 mg/L at steady state? One-compartment oral model, CL 5 L/h, V 50 L, ka 1 /h, 200 NHANES adults." ;;
    cpp)     P="I have a popPK paper at $PAPER. Use MVPapp to translate its final model into mrgsolve code and give me the .cpp file. I don't need a simulation yet." ;;
    rxode2)  P="I have a popPK paper at $PAPER. Use MVP to translate its final model into rxode2 code and give me the file." ;;
    nmctl)   P="Use MVP to turn the model in $PAPER into a NONMEM control stream." ;;
    nm2rx)   P="Use MVP to translate my NONMEM model $F/run1.ctl (with its .ext next to it) into rxode2." ;;
    skill)   P="Use MVPapp to simulate 100 mg oral once daily for 7 days in 50 NHANES adults with a 1-compartment oral model (CL 4 L/h, V 40 L, ka 1 /h). Save a plot in $D/out and tell me the median steady-state Cmax and trough." ;;
    repo)    P="Use MVPapp (https://github.com/stevechoy/MVPapp) to simulate 100 mg oral once daily for 7 days in 50 NHANES adults with a 1-compartment oral model (CL 4 L/h, V 40 L, ka 1 /h). Save a plot in $D/out and tell me the median steady-state Cmax and trough." ;;
    *)       echo "Unknown scenario: $sc (one of: $ALL)" >&2; continue ;;
  esac

  case $sc in
    skill)
      # the skill from this checkout, as if installed; no MCP tools
      mkdir -p .claude/skills && cp -r "$ROOT/claude-plugin/skills/mvpapp" .claude/skills/mvpapp
      echo '{"mcpServers": {}}' > mcp.json
      TOOLS="Bash Read Write Glob Skill" ;;
    repo)
      # no skill, no MCP: the agent must find its way from the repository. MVPapp must not be
      # installed, or the test shows nothing (run it in a fresh container or virtual machine).
      if Rscript -e 'quit(status = !requireNamespace("MVPapp", quietly = TRUE))' >/dev/null 2>&1; then
        echo "Skipping repo: MVPapp is installed here. Run it where MVPapp is not installed." >&2
        continue
      fi
      echo '{"mcpServers": {}}' > mcp.json
      TOOLS="Bash Read Write Edit Glob Grep WebFetch" ;;
    paper)
      echo "{\"mcpServers\": {\"mvpapp\": {\"command\": \"Rscript\", \"args\": [\"--no-init-file\", \"$FX/paper/mock-server.R\", \"$D/out\"]}}}" > mcp.json
      TOOLS="mcp__mvpapp" ;;
    *)
      echo "{\"mcpServers\": {\"mvpapp\": {\"command\": \"Rscript\", \"args\": [\"--no-init-file\", \"-e\", \"MVPapp::mvp_mcp_server(output_dir = '$D/out')\"]}}}" > mcp.json
      TOOLS="mcp__mvpapp" ;;
  esac

  echo "$P" > prompt.txt
  echo "$sc" > scenario.txt
  echo "Running $sc ..."
  timeout 1800 claude -p "$P" ${MODEL:+--model "$MODEL"} --strict-mcp-config --mcp-config mcp.json \
    --allowedTools $TOOLS --output-format stream-json --verbose > run.jsonl 2> err.txt
  echo "  done ($sc)"
done

Rscript --no-init-file "$HERE/summarise.R" "$OUT"
