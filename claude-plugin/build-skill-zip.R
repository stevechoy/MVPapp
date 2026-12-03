# Rebuild claude-plugin/mvpapp-skill.zip (the skill for uploading in the Claude
# app) after changing inst/ai/ (SKILL.md, references/) or the skill's scripts.
# Run from the repository root:  source("claude-plugin/build-skill-zip.R")
# Files are written with LF line endings (a CRLF shell script fails in Linux).
skill_dir <- file.path("claude-plugin", "skills", "mvpapp")
# the plugin's skill is a copy of inst/ai (plus scripts/)
unlink(file.path(skill_dir, "references"), recursive = TRUE)
for (f in list.files(file.path("inst", "ai"), recursive = TRUE)) {
  dir.create(file.path(skill_dir, dirname(f)), recursive = TRUE, showWarnings = FALSE)
  file.copy(file.path("inst", "ai", f), file.path(skill_dir, f), overwrite = TRUE)
}
tmp <- tempfile("skill")
files <- list.files(skill_dir, recursive = TRUE)
for (f in files) {
  dir.create(file.path(tmp, "mvpapp", dirname(f)), recursive = TRUE, showWarnings = FALSE)
  txt <- gsub("\r", "", readLines(file.path(skill_dir, f), warn = FALSE), fixed = TRUE)
  con <- file(file.path(tmp, "mvpapp", f), open = "wb")
  writeLines(txt, con, sep = "\n")
  close(con)
}
out <- file.path(normalizePath("claude-plugin"), "mvpapp-skill.zip")
unlink(out)
zip::zip(out, files = file.path("mvpapp", files), root = tmp, mode = "mirror")
message("Wrote ", out, " (", length(files), " files: ", paste(files, collapse = ", "), ")")
