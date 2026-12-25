# Models from publications: get a paper's text and its supplementary model
# files from a DOI, PubMed Central id, article link or file link, so that the
# model can be loaded (or translated) and simulated with the study's dosing.
#
# Open-access papers come from Europe PMC's REST API (full text and the
# supplementary files as a ZIP), which is meant for programs, unlike the
# article pages of PubMed Central and most publishers. Other papers: the
# publisher's PDF where the computer has access (citation_pdf_url).

epmc_base <- "https://www.ebi.ac.uk/europepmc/webservices/rest/"

# Download a URL to a file; FALSE (not an error) if it fails, without leaving a
# partial file. Large supplementary files get at least 5 minutes; pages and the first
# request to Europe PMC a short timeout, so that a blocked site fails in seconds. Tests mock this.
fetch_url <- function(url, dest, timeout = max(300, getOption("timeout", 60))) {
  old <- options(timeout = timeout)
  on.exit(options(old), add = TRUE)
  ok <- tryCatch({
    utils::download.file(url, dest, mode = "wb", quiet = TRUE, method = "libcurl",
                         headers = c(`User-Agent` = paste0("MVPapp/", mvp_version(),
                                                           " (R; https://github.com/stevechoy/MVPapp)")))
    TRUE
  }, error = function(e) FALSE, warning = function(w) FALSE)
  ok <- ok && file.exists(dest) && file.size(dest) > 0
  if (!ok) unlink(dest)
  ok
}

# The content of a page's <meta name="..." content="..."> tag (NA if none)
meta_content <- function(html, name) {
  if (is.null(html)) return(NA_character_)
  m <- regmatches(html, regexec(paste0(name, "\"? content=\"([^\"]+)\""), html))[[1]]
  if (length(m) == 2) m[2] else NA_character_
}

# The text at a URL, or NULL when it cannot be downloaded
fetch_text <- function(url, timeout = 30) {
  f <- tempfile()
  on.exit(unlink(f))
  if (!fetch_url(url, f, timeout = timeout)) return(NULL)
  paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

# Entities and tags out of XML/HTML text
unescape_xml <- function(x) {
  x <- gsub("&lt;", "<", x, fixed = TRUE)
  x <- gsub("&gt;", ">", x, fixed = TRUE)
  x <- gsub("&quot;", "\"", x, fixed = TRUE)
  x <- gsub("&apos;|&#39;", "'", x)
  x <- gsub("&nbsp;|&#160;|&#xa0;", " ", x, ignore.case = TRUE)
  for (m in unique(regmatches(x, gregexpr("&#x?[0-9A-Fa-f]+;", x))[[1]])) {
    code <- sub("^&#(x?)([0-9A-Fa-f]+);$", "\\1\\2", m)
    n <- if (startsWith(code, "x")) strtoi(substring(code, 2), 16L) else strtoi(code, 10L)
    if (!is.na(n) && n > 0) x <- gsub(m, intToUtf8(n), x, fixed = TRUE)
  }
  gsub("&amp;", "&", x, fixed = TRUE)
}

# Collapse runs of spaces and blank lines in text extracted from a paper
tidy_text <- function(x) {
  x <- gsub("[ \t]+", " ", x)
  x <- gsub(" *\n *", "\n", x)
  x <- gsub("\n{3,}", "\n\n", x)
  trimws(x)
}

# Full text (JATS XML) as plain text: headings, paragraphs, tables as rows;
# references left out
jats_text <- function(xml) {
  x <- gsub("(?s)<ref-list\\b.*?</ref-list>", "", xml, perl = TRUE)
  x <- gsub("(?s)<(contrib-group|aff|author-notes|permissions|funding-group|ack)\\b.*?</\\1>", "", x, perl = TRUE)
  x <- gsub("(?s)<article-title\\b[^>]*>(.*?)</article-title>", "\n# \\1\n", x, perl = TRUE)
  x <- gsub("(?s)<title(?:\\s[^>]*)?>(.*?)</title>", "\n\n## \\1\n", x, perl = TRUE)
  x <- gsub("<abstract\\b[^>]*>", "\n\n## Abstract\n", x, perl = TRUE)
  x <- gsub("<table-wrap\\b[^>]*>", "\n\n[Table] ", x, perl = TRUE)
  x <- gsub("<supplementary-material\\b[^>]*>", "\n\n[Supplementary material] ", x, perl = TRUE)
  x <- gsub("</t[dh]>", " | ", x)
  x <- gsub("</tr>", "\n", x)
  x <- gsub("</(p|caption|label|list-item|disp-formula)>", "\n", x)
  x <- gsub("<[^>]+>", "", x)
  tidy_text(unescape_xml(x))
}

# Text of a Word file (no extra package: a .docx is a ZIP of XML)
docx_text <- function(path) {
  tmp <- tempfile("docx")
  on.exit(unlink(tmp, recursive = TRUE))
  ok <- tryCatch({ zip::unzip(path, files = "word/document.xml", exdir = tmp); TRUE }, error = function(e) FALSE)
  doc <- file.path(tmp, "word", "document.xml")
  if (!ok || !file.exists(doc)) stop("Cannot read the Word file ", basename(path), ".", call. = FALSE)
  x <- paste(readLines(doc, warn = FALSE, encoding = "UTF-8"), collapse = "")
  x <- gsub("<w:tab/>", "\t", x, fixed = TRUE)
  x <- gsub("<w:br[^>]*/>", "\n", x)
  x <- gsub("</w:p>\\s*</w:tc>", "</w:tc>", x)        # a cell's last paragraph does not end the row
  x <- gsub("</w:tc>", " | ", x, fixed = TRUE)
  x <- gsub("</w:tr>", "\n", x, fixed = TRUE)
  x <- gsub("</w:p>", "\n", x, fixed = TRUE)
  x <- gsub("<[^>]+>", "", x)
  x <- unescape_xml(x)
  x <- gsub("[ ]+", " ", x)
  trimws(gsub("\n{3,}", "\n\n", x))
}

# What the user gave: a PubMed Central id, a PubMed id, a DOI, a file link or a web page
parse_paper_source <- function(source) {
  s <- trimws(utils::URLdecode(source))
  pmc <- regmatches(s, regexpr("PMC[0-9]+", s, ignore.case = TRUE))
  if (length(pmc)) return(list(type = "pmcid", id = toupper(pmc)))
  pmid <- regmatches(s,
                     regexec("^(?:PMID:?\\s*)?([0-9]{6,9})$|pubmed\\.ncbi\\.nlm\\.nih\\.gov/([0-9]{6,9})", s,
                             perl = TRUE))[[1]]
  if (length(pmid) && any(nzchar(pmid[-1]))) return(list(type = "pmid", id = pmid[-1][nzchar(pmid[-1])][1]))
  # Europe PMC's page of a PubMed article
  epmc <- regmatches(s, regexec("europepmc\\.org/(?:article|abstract)/med/([0-9]+)", s, ignore.case = TRUE,
                                perl = TRUE))[[1]]
  if (length(epmc)) return(list(type = "pmid", id = epmc[2]))
  # bioRxiv and medRxiv links end with a version, which is not part of the DOI (10.1101/2023.05.01.538912v1.full)
  preprint <- regmatches(s, regexec("(10\\.(?:1101|64898)/[0-9.]+)v[0-9]+", s, perl = TRUE))[[1]]
  if (length(preprint)) return(list(type = "doi", id = preprint[2]))
  if (grepl("^https?://", s, ignore.case = TRUE)) {
    path <- sub("[?#].*$", "", s)
    if (grepl("\\.(ctl|mod|lst|ext|txt|cpp|pdf|zip|docx|csv|r)$", path, ignore.case = TRUE)) {
      return(list(type = "file", id = s))
    }
  }
  doi <- regmatches(s, regexpr("10\\.[0-9]{4,9}/[^[:space:]\"<>?#]+", s, perl = TRUE))
  if (length(doi)) {
    doi <- sub("(/(full|abstract|pdf|epdf|html)|\\.pdf|[.,;)])$", "", doi)
    return(list(type = "doi", id = doi))
  }
  if (grepl("^https?://", s, ignore.case = TRUE)) return(list(type = "page", id = s))
  stop("Give a DOI (e.g. 10.1002/psp4.70023), a PubMed Central id (PMC1234567), a PubMed id, or a link to ",
       "the article or to a model file.", call. = FALSE)
}

# Europe PMC record (lite) for a DOI, PubMed id or PubMed Central id
epmc_record <- function(type, id) {
  query <- switch(type, doi = paste0("DOI:\"", id, "\""), pmid = paste0("EXT_ID:", id, " AND SRC:MED"),
                  pmcid = paste0("PMCID:", id))
  xml <- fetch_text(paste0(epmc_base, "search?resultType=lite&pageSize=1&query=",
                           utils::URLencode(query, reserved = TRUE)), timeout = 15)
  if (is.null(xml)) return(NULL)
  field <- function(tag) {
    m <- regmatches(xml, regexec(paste0("<", tag, ">([^<]*)</", tag, ">"), xml))[[1]]
    if (length(m) == 2) unescape_xml(m[2]) else NA_character_
  }
  if (is.na(field("id"))) return(list(found = FALSE))
  list(found = TRUE, pmcid = field("pmcid"), doi = field("doi"), title = field("title"),
       open_access = identical(field("isOpenAccess"), "Y"))
}

# Unzip only entries whose paths stay inside exdir ("Zip Slip": entries such as
# "../../.Rprofile" or absolute paths are skipped). Returns the number skipped.
safe_unzip <- function(zipfile, exdir) {
  entries <- tryCatch(zip::zip_list(zipfile)$filename, error = function(e) NULL)
  if (is.null(entries)) return(0L)
  parts  <- strsplit(gsub("\\\\", "/", entries), "/", fixed = TRUE)
  unsafe <- grepl("^(/|[A-Za-z]:)", gsub("\\\\", "/", entries)) |
    vapply(parts, function(x) any(x == ".."), logical(1))
  ok <- entries[!unsafe & !grepl("/$", entries)]
  if (length(ok)) {
    dir.create(exdir, recursive = TRUE, showWarnings = FALSE)
    tryCatch(zip::unzip(zipfile, files = ok, exdir = exdir), error = function(e) NULL)
  }
  sum(unsafe)
}

# Unzip (also ZIPs inside the ZIP) into dir; returns the number of unsafe entries skipped
unzip_all <- function(zipfile, dir) {
  skipped <- safe_unzip(zipfile, dir)
  inner <- list.files(dir, pattern = "\\.zip$", recursive = TRUE, full.names = TRUE, ignore.case = TRUE)
  for (z in setdiff(normalizePath(inner), normalizePath(zipfile, mustWork = FALSE))) {
    sub_dir <- sub("\\.zip$", "", z, ignore.case = TRUE)
    skipped <- skipped + safe_unzip(z, sub_dir)
    unlink(z)
  }
  invisible(skipped)
}

# Each file: a NONMEM model, NONMEM estimates (.ext), mrgsolve code, a document, data or other
classify_paper_files <- function(dir) {
  paths <- list.files(dir, recursive = TRUE, full.names = TRUE)
  paths <- paths[!grepl("(^|/)(__MACOSX|\\.)", sub(dir, "", paths, fixed = TRUE))]
  if (!length(paths)) {
    return(data.frame(file = character(), kind = character(), size_kb = numeric(), path = character()))
  }
  kind <- vapply(paths, function(p) {
    ext <- tolower(tools::file_ext(p))
    if (ext == "ext") return("NONMEM estimates (.ext)")
    if (ext %in% c("csv", "xls", "xlsx", "tab", "dat")) return("data")
    if (ext %in% c("ctl", "mod", "lst", "txt", "cpp", "pdf", "docx", "r", "nmctl")) {
      k <- tryCatch(read_model_file(p)$kind, error = function(e) "other")
      return(switch(k, nonmem = "NONMEM model", mrgsolve = "mrgsolve model", document = "document", k))
    }
    "other"
  }, character(1))
  out <- data.frame(file = substring(paths, nchar(dir) + 2), kind = unname(kind),
                    size_kb = round(file.size(paths) / 1024, 1), path = normalizePath(paths), stringsAsFactors = FALSE)
  order_kind <- c("NONMEM model", "NONMEM estimates (.ext)", "mrgsolve model", "document", "data", "other")
  out[order(match(out$kind, order_kind), out$file), , drop = FALSE]
}

#' Get a model from a publication
#'
#' Downloads a paper and its supplementary files from a DOI, a PubMed Central
#' or PubMed id, a link to the article, or a link to a model file, so that the
#' model can be loaded with [mvp_model()] (or translated, see
#' [mvp_translate()]) and simulated with the study's dosing. Open-access papers
#' come from Europe PMC (full text and supplementary files); for other papers
#' the publisher's PDF is downloaded if this computer has access to it.
#' Supplementary ZIP files are unpacked, and each file is classified: NONMEM
#' control streams and their `.ext` estimates, mrgsolve code, documents
#' (PDF, Word, text) and data.
#'
#' @param source A DOI (`"10.1002/psp4.70023"` or a `doi.org` link), a PubMed
#'   Central id (`"PMC1234567"`), a PubMed id, a link to the article page
#'   (also on bioRxiv, medRxiv or Europe PMC), or a link to a file (`.ctl`,
#'   `.mod`, `.txt`, `.cpp`, `.pdf`, `.docx`, `.zip`).
#' @param dir Folder to save the files in (default: a new temporary folder). If
#'   it already holds files, a new subfolder of it is used, so that only this
#'   paper's files are listed.
#'
#' @returns An `mvp_paper` object: a list with `title`, `doi`, `pmcid`,
#'   `open_access`, `text` (the paper as plain text, without references, also
#'   saved as `paper.txt`), `files` (a data frame of the files with `kind` and
#'   `path`), `dir` and `notes` (what could not be found). Load a model file
#'   with `mvp_model(file = files$path[i])`.
#' @seealso [mvp_model()], [mvp_translation_prompt()]
#' @examples
#' \dontrun{
#' paper <- mvp_fetch_paper("PMC1234567")   # needs internet access
#' paper                                    # title, files found
#' ctl <- paper$files$path[paper$files$kind == "NONMEM model"][1]
#' mod <- mvp_model(file = ctl)             # translated with nonmem2mrgsolve if the .ext is there
#' }
#' @export
mvp_fetch_paper <- function(source, dir = NULL) {
  if (!is.character(source) || length(source) != 1 || !nzchar(trimws(source))) {
    stop("`source` must be a DOI, a PubMed Central id or a link.", call. = FALSE)
  }
  src <- parse_paper_source(source)
  dir <- dir %||% tempfile("paper_")
  if (dir.exists(dir) && length(list.files(dir, all.files = TRUE, no.. = TRUE))) {
    dir <- tempfile(format(Sys.time(), "paper_%Y%m%d_"), tmpdir = dir)
  }
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  dir <- normalizePath(dir)
  paper <- list(source = source, title = NA_character_, doi = NA_character_, pmcid = NA_character_,
                open_access = NA, text = NA_character_, text_file = NA_character_, dir = dir, notes = character())
  note <- function(...) paper$notes <<- c(paper$notes, paste0(...))

  if (src$type == "file") {
    name <- basename(sub("[?#].*$", "", src$id))
    dest <- file.path(dir, name)
    if (!fetch_url(src$id, dest)) {
      stop("Could not download ", src$id, ". Download it yourself and give its location.", call. = FALSE)
    }
    if (grepl("\\.zip$", name, ignore.case = TRUE)) {
      skipped <- unzip_all(dest, dir)
      unlink(dest)
      if (skipped) note(skipped, " file(s) in the ZIP were not extracted: their paths point outside the folder.")
    }
    note("Downloaded a file; no paper text (give the paper's DOI for its dosing and sampling).")
  } else {
    page_html <- NULL
    if (src$type == "page") {
      page_html <- fetch_text(src$id)
      doi <- meta_content(page_html, "citation_doi")
      if (!is.na(doi)) src <- list(type = "doi", id = doi)
    }
    rec <- if (src$type %in% c("doi", "pmid", "pmcid")) epmc_record(src$type, src$id) else NULL
    if (src$type == "pmcid") paper$pmcid <- src$id
    if (src$type == "doi") paper$doi <- src$id
    if (!is.null(rec) && isTRUE(rec$found)) {
      paper$title <- rec$title
      paper$doi <- if (is.na(rec$doi)) paper$doi else rec$doi
      paper$pmcid <- if (is.na(rec$pmcid)) paper$pmcid else rec$pmcid
      paper$open_access <- rec$open_access
    } else if (is.null(rec) && src$type != "page") {
      note("Europe PMC (www.ebi.ac.uk) could not be reached from here (no internet access, or the site is ",
           "not on this network's allowlist). Instead: read the open-access paper with your own web tools, ",
           "attach the PDF and supplementary files, or allow www.ebi.ac.uk.")
    }

    # open access: full text and supplementary files from Europe PMC (skipped if it was not reached)
    if (!is.na(paper$pmcid) && !is.null(rec)) {
      xml <- fetch_text(paste0(epmc_base, paper$pmcid, "/fullTextXML"))
      if (!is.null(xml) && grepl("<body", xml, fixed = TRUE)) {
        paper$text <- jats_text(xml)
        if (is.na(paper$title)) {
          t <- regmatches(xml, regexec("(?s)<article-title[^>]*>(.*?)</article-title>", xml, perl = TRUE))[[1]]
          if (length(t) == 2) paper$title <- tidy_text(unescape_xml(gsub("<[^>]+>", "", t[2])))
        }
      } else {
        note("The full text is not available from Europe PMC (not open access?).")
      }
      supp <- file.path(dir, "supplementary.zip")
      if (fetch_url(paste0(epmc_base, paper$pmcid, "/supplementaryFiles"), supp)) {
        skipped <- unzip_all(supp, file.path(dir, "supplementary"))
        unlink(supp)
        if (skipped) note(skipped, " file(s) in the ZIP were not extracted: their paths point outside the folder.")
      } else {
        note("No supplementary files from Europe PMC.")
      }
    }

    # otherwise: the publisher's PDF, if this computer has access
    if (is.na(paper$text)) {
      landing <- page_html %||% (if (!is.na(paper$doi)) fetch_text(paste0("https://doi.org/", paper$doi)))
      pdf_url <- meta_content(landing, "citation_pdf_url")
      pdf <- file.path(dir, "paper.pdf")
      if (!is.na(pdf_url) && fetch_url(pdf_url, pdf) && identical(readBin(pdf, "raw", 4), charToRaw("%PDF"))) {
        if (requireNamespace("pdftools", quietly = TRUE)) {
          paper$text <- tidy_text(paste(pdftools::pdf_text(pdf), collapse = "\n\n"))
        } else {
          note("The paper's PDF was downloaded; install pdftools to read its text.")
        }
      } else {
        unlink(pdf)
        note("The paper's text could not be downloaded (paywalled, or the publisher blocks downloads). ",
             "Download the PDF and the supplementary files yourself and give their location (or attach them).")
      }
      if (!any(grepl("supplementary", list.files(dir)))) {
        note("Supplementary files are only found for open-access papers in Europe PMC; ",
             "download them from the article page if the model code is there.")
      }
    }
  }

  if (!is.na(paper$text)) {
    paper$text_file <- file.path(dir, "paper.txt")
    writeLines(paper$text, paper$text_file, useBytes = TRUE)
  }
  paper$files <- classify_paper_files(dir)
  paper$files <- paper$files[paper$files$file != "paper.txt", , drop = FALSE]
  rownames(paper$files) <- NULL
  structure(paper, class = "mvp_paper")
}

#' @export
print.mvp_paper <- function(x, ...) {
  cat("<mvp_paper>", if (!is.na(x$title)) x$title else x$source, "\n")
  ids <- c(if (!is.na(x$doi)) paste("DOI", x$doi), if (!is.na(x$pmcid)) x$pmcid,
           if (isTRUE(x$open_access)) "open access")
  if (length(ids)) cat(" ", paste(ids, collapse = ", "), "\n")
  cat("  Paper text:", if (is.na(x$text)) "not available" else paste0(nchar(x$text), " characters (", x$text_file, ")"),
      "\n")
  cat("  Files in", x$dir, "\n")
  if (nrow(x$files)) print(x$files[c("file", "kind", "size_kb")], row.names = FALSE) else cat("  (none)\n")
  for (n in x$notes) cat("  Note:", n, "\n")
  invisible(x)
}
