# The setup instructions for AI assistants are repeated in several files (README, the article
# "Using MVPapp with AI", the plugin README, the skill, AGENTS.md). These tests check that the
# copies agree, so that an assistant reading any one of them gets current instructions.
# They read the source tree only (not the installed package), so they are skipped in
# R CMD check: run them with devtools::test() (or testthat::test_file() on this file).

root <- test_path("..", "..")
has_source <- file.exists(file.path(root, "README.Rmd")) && file.exists(file.path(root, "claude-plugin"))

read_doc <- function(path) {
  x <- paste(readLines(file.path(root, path), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  x <- gsub("[‘’]", "'", x)          # pandoc's curly quotes (README.md)
  x <- gsub("[“”]", "\"", x)
  x <- gsub("…", "...", x, fixed = TRUE)
  x <- gsub("\\\\([<>])", "\\1", x)            # pandoc's escapes
  gsub("\\s+", " ", x)                         # line wrapping
}
expect_mentions <- function(path, text) {
  found <- grepl(tolower(text), tolower(read_doc(path)), fixed = TRUE)
  expect(found, sprintf("%s does not say: %s", path, text))
}

setup_cmd <- "mvp_mcp_config(install = TRUE, test = TRUE)"
note_110  <- "MVPapp 1.1.0, leave out `test = TRUE`"
not_both  <- "the skill or the plugin, not both"
name_repo <- "name the GitHub repository in your request"
installer <- "claude-plugin/skills/mvpapp/scripts/install_mvpapp.sh"
skill     <- "claude-plugin/skills/mvpapp/SKILL.md"

test_that("the Claude Desktop setup command and the 1.1.0 note agree", {
  skip_if_not(has_source, "not run from the source tree")
  for (f in c("vignettes/using-ai.Rmd", "inst/ai/references/mcp-tools.md")) {
    expect_mentions(f, setup_cmd)
    expect_mentions(f, note_110)
  }
  expect_mentions("R/mcp.R", setup_cmd)                        # the help page of mvp_mcp_config()
  # the README leads with the skill and sends MCP users to the article
  for (f in c("README.Rmd", "README.md")) {
    expect_mentions(f, "Advanced: MCP server")
    expect_mentions(f, "R and MVPapp on your computer")
  }
})

test_that("the docs say to install the skill or the plugin, not both", {
  skip_if_not(has_source, "not run from the source tree")
  for (f in c("README.Rmd", "README.md", "vignettes/using-ai.Rmd", "claude-plugin/README.md")) {
    expect_mentions(f, not_both)
  }
})

test_that("the docs give both ways to upload the skill and say how to update it", {
  skip_if_not(has_source, "not run from the source tree")
  for (f in c("README.Rmd", "README.md", "vignettes/using-ai.Rmd", "claude-plugin/README.md")) {
    expect_mentions(f, "Customize > Skills")
    expect_mentions(f, "Plugins > Add > Upload plugin")
    expect_mentions(f, "Updating to a new version")
  }
  for (f in c("vignettes/using-ai.Rmd", "claude-plugin/README.md")) {
    expect_mentions(f, "claude plugin marketplace update mvpapp")
    expect_mentions(f, "claude plugin update mvpapp@mvpapp")
  }
})

test_that("the paste-in paragraph and the no-skill advice are the same everywhere", {
  skip_if_not(has_source, "not run from the source tree")
  files <- c("README.Rmd", "vignettes/using-ai.Rmd", "claude-plugin/README.md")
  paragraph <- vapply(files, function(f) {
    m <- regmatches(read_doc(f), regexpr("Use MVP \\(the MVPapp R package\\) for this\\..*?follow them\\.",
                                         read_doc(f), perl = TRUE))
    if (length(m)) m else NA_character_
  }, character(1))
  expect_false(anyNA(paragraph),
               info = paste("no paste-in paragraph in", paste(files[is.na(paragraph)], collapse = ", ")))
  expect_length(unique(paragraph), 1)
  expect_true(grepl(installer, paragraph[[1]], fixed = TRUE))
  for (f in c(files, "README.md")) expect_mentions(f, name_repo)
})

test_that("the agent pointers name files that exist", {
  skip_if_not(has_source, "not run from the source tree")
  for (f in c("README.Rmd", "README.md")) {
    expect_mentions(f, "For AI agents:")
    expect_mentions(f, installer)
    expect_mentions(f, paste0("raw.githubusercontent.com/stevechoy/MVPapp/master/", skill))
  }
  expect_mentions("AGENTS.md", installer)
  expect_mentions("AGENTS.md", "inst/ai/SKILL.md")
  expect_true(file.exists(file.path(root, installer)))
  expect_true(file.exists(file.path(root, skill)))
  expect_true(file.exists(file.path(root, "inst", "ai", "SKILL.md")))
})

test_that("the skill ZIP holds the current skill", {
  skip_if_not(has_source, "not run from the source tree")
  zip_file <- file.path(root, "claude-plugin", "mvpapp-skill.zip")
  expect_true(file.exists(zip_file))
  tmp <- tempfile("skill-zip")
  on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
  utils::unzip(zip_file, exdir = tmp)
  for (f in list.files(file.path(root, "inst", "ai"), recursive = TRUE)) {
    in_zip <- file.path(tmp, "mvpapp", f)
    expect(file.exists(in_zip), paste("the skill ZIP lacks", f))
    if (file.exists(in_zip)) {
      same <- identical(gsub("\r", "", readLines(in_zip, warn = FALSE)),
                        gsub("\r", "", readLines(file.path(root, "inst", "ai", f), warn = FALSE)))
      expect(same, paste0("the skill ZIP has an old ", f, ": run source(\"claude-plugin/build-skill-zip.R\")"))
    }
  }
})
