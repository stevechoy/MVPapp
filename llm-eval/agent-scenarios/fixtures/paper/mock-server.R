# MCP server whose paper downloads are answered from this folder (no network): the "paper"
# scenario's DOI 10.99999/mvpapp.test.0001 is invented. Usage: Rscript mock-server.R <output_dir>
library(MVPapp)
fx <- dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))))
mock <- function(url, dest, ...) {
  src <- if (grepl("/search\\?", url)) "search.xml" else if (grepl("fullTextXML$", url)) "full.xml" else NA
  if (is.na(src)) return(FALSE)
  file.copy(file.path(fx, src), dest, overwrite = TRUE)
}
assignInNamespace("fetch_url", mock, "MVPapp")
mvp_mcp_server(output_dir = commandArgs(TRUE)[1])
