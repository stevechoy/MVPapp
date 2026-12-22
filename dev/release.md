# MVPapp: release routine (CRAN)

CRAN asks for one to two months between updates.

## Before submitting

1. **Record changes as you go.** Work on `dev` with the version at `X.Y.Z.9000`, and add every
   change users notice to the development section of `NEWS.md`.
2. **Check the current version on CRAN.** Look at CRAN's check results page for the version
   already there, and fix anything it reports.
3. **Bump the version.** Run `usethis::use_version("patch")` (or `"minor"`), which turns the NEWS
   heading into the version. Rewrite `cran-comments.md` for an update: no "new submission" note;
   mention any reverse dependencies.
4. **Run the checks:**
   - `devtools::document()`;
   - `devtools::check()` with all Suggests installed (incl. ncar, nonmem2mrgsolve from
     r-universe, rxode2) and with `args = "--as-cran"`;
   - `urlchecker::url_check()` and `spelling::spell_check_package()`;
   - `devtools::check_win_devel()` and `devtools::check_mac_release()`;
   - GitHub Actions green on `master`.

   Fill in the test environments in `cran-comments.md`, and check that each changed vignette's
   "Last updated" date is current.
5. **Test by hand** what CI cannot: the app in a browser, the skill in the Claude app, and the MCP
   server in Claude Desktop (including opening the app).
6. **Submit.** Fast-forward `master` to `dev`, run `devtools::submit_cran()` and confirm the email
   link. Do not commit `CRAN-SUBMISSION` until after acceptance.

## After acceptance

`usethis::use_github_release()` fails on this repository: GitHub registers `stevechoy/MVPapp` as a
fork of `Boehringer-Ingelheim/MVPapp`. Do not "Leave fork network": it drops issues, PRs and stars.
Release by hand instead. Below, `X.Y.Z` is the version and `<sha>` is the `SHA:` line of
`CRAN-SUBMISSION`.

1. **Tag the submitted commit:** `git tag -a vX.Y.Z <sha> -m "MVPapp X.Y.Z (CRAN)"`, then
   `git push origin vX.Y.Z`.
2. **Publish the GitHub release.** On github.com/stevechoy/MVPapp: Releases > Draft a new release,
   choose tag `vX.Y.Z` and the title "MVPapp X.Y.Z". Paste the `# MVPapp X.Y.Z` section of
   `NEWS.md`, tick "Set as the latest release" and Publish.
3. **Tidy the branches:** `git rm CRAN-SUBMISSION`, commit, push `master`, and fast-forward `dev`
   (`git push origin master:dev`).
4. **Start the next version:** `usethis::use_dev_version()` (`X.Y.Z.9000` and a new development
   heading in NEWS).
5. **Raise the skill's minimum version:** `MIN_VERSION` in
   `claude-plugin/skills/mvpapp/scripts/install_mvpapp.sh`, when the skill relies on the new
   version (now `1.1.0.9000`: set it to `1.1.1` once that is on CRAN). Then run
   `source("claude-plugin/build-skill-zip.R")`.
6. **Watch the results.** Keep an eye on CRAN's check results for the new version for a couple of
   weeks.
