#!/usr/bin/env bash
# Install R and MVPapp in a Linux sandbox (e.g. an AI assistant's code
# execution environment), where CRAN is often blocked but the Ubuntu/Debian
# archives and GitHub are reachable.
#
# Order: (1) an installed MVPapp >= MIN_VERSION is used as is; (2) R from apt if
# missing; (3) CRAN-like repositories, if reachable; (4) otherwise R packages
# from apt ("r-cran-*") plus source builds from GitHub for the few that apt
# lacks (mrgsolve, shinyAce, shinyWidgets, MVPapp; NonCompart and ncar for NCA).
#
# Usage:  bash install_mvpapp.sh
#   MVPAPP_REF=dev bash install_mvpapp.sh   # MVPapp from another branch or tag
#   WITH_NCA=0 bash install_mvpapp.sh       # skip the NCA packages
# Takes a few minutes the first time (compiles mrgsolve). Exit status 0 = ready.

set -u
MIN_VERSION="1.1.0.9000"   # the skill needs 1.1.1; until it is on CRAN, the development version (see dev/release.md)
MVPAPP_REF="${MVPAPP_REF:-master}"
WITH_NCA="${WITH_NCA:-1}"
JOBS="$(nproc 2>/dev/null || echo 2)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

log()  { echo "[mvpapp] $*"; }
fail() { echo "[mvpapp] FAILED: $*" >&2; exit 1; }

have_pkg() { Rscript -e "quit(status = !requireNamespace('$1', quietly = TRUE))" >/dev/null 2>&1; }
have_mvpapp() {
  Rscript -e "quit(status = !(requireNamespace('MVPapp', quietly = TRUE) && packageVersion('MVPapp') >= '$MIN_VERSION'))" >/dev/null 2>&1
}
reachable() { [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$1" 2>/dev/null)" = "200" ]; }

if command -v Rscript >/dev/null 2>&1 && have_mvpapp; then
  log "MVPapp $(Rscript -e 'cat(format(packageVersion("MVPapp")))') is installed and ready."
  exit 0
fi

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then SUDO="sudo -n"; fi
fi
apt_install() {
  command -v apt-get >/dev/null 2>&1 || return 1
  DEBIAN_FRONTEND=noninteractive $SUDO apt-get install -y -qq --no-install-recommends "$@" >/dev/null 2>&1
}
APT_UPDATED=0
apt_update() {
  [ "$APT_UPDATED" = 1 ] && return 0
  command -v apt-get >/dev/null 2>&1 || return 1
  $SUDO apt-get update -qq >/dev/null 2>&1 && APT_UPDATED=1
}

# 1. R and the build tools ----------------------------------------------------
if ! command -v Rscript >/dev/null 2>&1; then
  log "Installing R from the system packages..."
  apt_update || fail "R is not installed and apt-get is not available or not allowed here."
  apt_install r-base-core r-base-dev git curl || fail "Could not install R with apt-get (no network access to the package archive?)."
fi
command -v git >/dev/null 2>&1 || { apt_update; apt_install git; }
command -v g++ >/dev/null 2>&1 || { apt_update; apt_install r-base-dev; }
command -v g++ >/dev/null 2>&1 || fail "No C++ compiler (needed by mrgsolve); install r-base-dev."

LIB="$(Rscript -e 'l <- .libPaths(); l <- l[file.access(l, 2) == 0]; cat(if (length(l)) l[1] else "")')"
if [ -z "$LIB" ]; then
  # No writable library: use ~/R/library, and record it in ~/.Renviron so that later
  # R sessions (not only this script) find the packages installed there
  LIB="$HOME/R/library"; mkdir -p "$LIB"
  export R_LIBS_USER="$LIB"
  if ! grep -qs "^R_LIBS_USER=" "$HOME/.Renviron"; then
    echo "R_LIBS_USER=$LIB" >> "$HOME/.Renviron"
  else
    log "Note: ~/.Renviron already sets R_LIBS_USER; in R, run .libPaths(c('$LIB', .libPaths())) to use MVPapp."
  fi
fi
log "R $(Rscript -e 'cat(format(getRversion()))'), installing into $LIB"

# 2. CRAN-like repositories, if reachable ---------------------------------------
CODENAME="$( . /etc/os-release 2>/dev/null; echo "${VERSION_CODENAME:-}")"
REPOS=""
for r in "https://stevechoy.r-universe.dev" \
         ${CODENAME:+"https://packagemanager.posit.co/cran/__linux__/$CODENAME/latest"} \
         "https://cloud.r-project.org"; do
  if reachable "$r/src/contrib/PACKAGES"; then REPOS="$REPOS'$r',"; fi
done
if [ -n "$REPOS" ]; then
  log "Package repositories reachable: installing MVPapp from them..."
  NCA_PKGS=""; [ "$WITH_NCA" = 1 ] && NCA_PKGS=", 'NonCompart', 'ncar'"
  Rscript -e "options(Ncpus = $JOBS); install.packages(c('MVPapp', 'GGally'$NCA_PKGS), lib = '$LIB', repos = c(${REPOS%,}), quiet = TRUE)" >/dev/null 2>&1
  if have_mvpapp; then log "MVPapp is ready."; exit 0; fi
  log "MVPapp >= $MIN_VERSION is not in those repositories yet; building it from GitHub."
fi

# 3. R packages from apt (r-cran-*) -------------------------------------------
# MVPapp's imports and those of the packages built from GitHub below.
CRAN_DEPS="bslib cowplot data.table dplyr DT flextable ggplot2 htmltools magrittr plotly rhandsontable
rlang scales shiny shinyBS shinycssloaders shinydashboard shinyFiles shinyjs shinythemes stringr tidyr zip
Rcpp RcppArmadillo BH tibble tidyselect lifecycle glue jsonlite sass GGally"
MISSING=""
for p in $CRAN_DEPS; do have_pkg "$p" || MISSING="$MISSING $p"; done
if [ -n "$MISSING" ]; then
  log "Installing R packages from the system archive:$MISSING"
  apt_update
  APT_PKGS=""
  for p in $MISSING; do
    deb="r-cran-$(echo "$p" | tr '[:upper:]' '[:lower:]')"
    apt-cache show "$deb" >/dev/null 2>&1 && APT_PKGS="$APT_PKGS $deb"
  done
  # shellcheck disable=SC2086
  [ -n "$APT_PKGS" ] && apt_install $APT_PKGS
  STILL=""
  for p in $MISSING; do have_pkg "$p" || STILL="$STILL $p"; done
  [ -n "$(echo "$STILL" | tr -d ' ')" ] && [ "$STILL" != " GGally" ] && \
    fail "These R packages are missing and could not be installed from the system archive:$STILL"
fi

# 4. Source builds from GitHub (pinned CRAN releases) --------------------------
gh_install() { # package, owner/repo, ref (tag, branch or commit)
  local pkg="$1" repo="$2" ref="$3" dir="$WORK/$1"
  log "Building $pkg from github.com/$repo ($ref)..."
  mkdir -p "$dir" && git -C "$dir" init -q && git -C "$dir" remote add origin "https://github.com/$repo.git" &&
    git -C "$dir" fetch -q --depth 1 origin "$ref" && git -C "$dir" checkout -q FETCH_HEAD ||
    { log "Could not download $repo (is github.com reachable?)."; return 1; }
  MAKEFLAGS="-j$JOBS" R CMD INSTALL --no-docs --no-multiarch -l "$LIB" "$dir" >"$WORK/$pkg.log" 2>&1 ||
    { tail -20 "$WORK/$pkg.log" >&2; log "Building $pkg failed."; return 1; }
}

# CRAN releases, from CRAN's read-only mirror on GitHub (github.com/cran)
have_pkg mrgsolve     || gh_install mrgsolve     cran/mrgsolve 2.0.1 || fail "mrgsolve"
have_pkg shinyAce     || gh_install shinyAce     cran/shinyAce 0.4.4 || fail "shinyAce"
have_pkg shinyWidgets || gh_install shinyWidgets cran/shinyWidgets 0.9.1 || fail "shinyWidgets"
if [ "$WITH_NCA" = 1 ]; then
  have_pkg NonCompart  || gh_install NonCompart  cran/NonCompart 0.8.5 || log "NCA will not be available."
  have_pkg R.methodsS3 || gh_install R.methodsS3 cran/R.methodsS3 1.8.2 || true
  have_pkg R.oo        || gh_install R.oo        cran/R.oo 1.27.1 || true
  have_pkg ncar        || gh_install ncar        cran/ncar 0.7.3 || log "NCA tables need ncar; they will not be available."
fi
have_mvpapp || gh_install MVPapp stevechoy/MVPapp "$MVPAPP_REF" || fail "MVPapp"

if have_mvpapp; then
  log "MVPapp $(Rscript -e 'cat(format(packageVersion("MVPapp")))') is ready."
else
  fail "MVPapp $MVPAPP_REF installed, but it is older than $MIN_VERSION (try MVPAPP_REF=dev)."
fi
