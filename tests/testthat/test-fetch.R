# Models from publications (no network: downloads are mocked with Europe PMC-like responses)

make_docx <- function(path, paragraphs) {
  tmp <- tempfile("docx"); dir.create(file.path(tmp, "word"), recursive = TRUE)
  body <- paste0("<w:p><w:r><w:t>", paragraphs, "</w:t></w:r></w:p>", collapse = "")
  writeLines(paste0('<?xml version="1.0"?><w:document xmlns:w="w"><w:body>', body,
                    "<w:tbl><w:tr><w:tc><w:p><w:r><w:t>CL</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>3.5</w:t></w:r></w:p></w:tc></w:tr></w:tbl>",
                    "</w:body></w:document>"), file.path(tmp, "word", "document.xml"))
  zip::zip(normalizePath(path, mustWork = FALSE), files = "word/document.xml", root = tmp)
  path
}

epmc_fixtures <- function() {
  dir <- tempfile("epmc"); dir.create(dir)
  search <- '<responseWrapper><hitCount>1</hitCount><resultList><result><id>12345678</id><source>MED</source><pmid>12345678</pmid><pmcid>PMC7654321</pmcid><doi>10.1002/psp4.99999</doi><title>Population PK of drug X &amp; its dosing in children</title><isOpenAccess>Y</isOpenAccess></result></resultList></responseWrapper>'
  writeLines(search, file.path(dir, "search.xml"))
  jats <- paste0('<article><front><article-meta><title-group><article-title>Population PK of drug X &amp; its dosing in children</article-title></title-group>',
                 '<contrib-group><contrib>A. Author</contrib></contrib-group><abstract><p>A one-compartment model.</p></abstract></article-meta></front>',
                 '<body><sec><title>Methods</title><p>Patients received 100 mg once daily for 14 days. PK samples were taken pre-dose and at 0.5, 1, 2, 4, 8 and 24&#xa0;h after dosing on days 1 and 14.</p>',
                 '<table-wrap><caption><p>Final estimates</p></caption><table><tr><th>Parameter</th><th>Estimate</th></tr><tr><td>CL (L/h)</td><td>3.5</td></tr></table></table-wrap>',
                 '<supplementary-material><label>Data S1</label><caption><p>NONMEM control stream</p></caption></supplementary-material></sec></body>',
                 '<back><ref-list><ref>Smith J. A reference that should not appear.</ref></ref-list></back></article>')
  writeLines(jats, file.path(dir, "full.xml"))
  supp <- file.path(dir, "supp"); dir.create(supp)
  file.copy(test_path("fixtures", "run1.ctl"), file.path(supp, "run1.ctl"))
  file.copy(test_path("fixtures", "run1.ext"), file.path(supp, "run1.ext"))
  make_docx(file.path(supp, "Supplement S2.docx"), c("Appendix: final model code", readLines(test_path("fixtures", "run1.ctl"))))
  writeLines(c("ID,TIME,DV", "1,1,2"), file.path(supp, "data.csv"))
  zip::zip(file.path(dir, "supp.zip"), files = list.files(supp), root = supp)
  dir
}

mock_fetch <- function(fx, fail = character()) {
  function(url, dest, ...) {
    src <- if (grepl("/search\\?", url)) "search.xml" else if (grepl("fullTextXML$", url)) "full.xml" else
      if (grepl("supplementaryFiles$", url)) "supp.zip" else if (grepl("model\\.ctl$", url)) "ctl" else NA
    if (is.na(src) || any(vapply(fail, grepl, logical(1), x = url))) return(FALSE)
    if (src == "ctl") return(file.copy(test_path("fixtures", "run1.ctl"), dest, overwrite = TRUE))
    file.copy(file.path(fx, src), dest, overwrite = TRUE)
  }
}

test_that("paper sources are recognised", {
  p <- MVPapp:::parse_paper_source
  expect_equal(p("PMC7654321"), list(type = "pmcid", id = "PMC7654321"))
  expect_equal(p("https://pmc.ncbi.nlm.nih.gov/articles/pmc7654321/")$id, "PMC7654321")
  expect_equal(p("10.1002/psp4.70023"), list(type = "doi", id = "10.1002/psp4.70023"))
  expect_equal(p("https://doi.org/10.1002/psp4.70023")$id, "10.1002/psp4.70023")
  expect_equal(p("https://ascpt.onlinelibrary.wiley.com/doi/full/10.1002/psp4.70023")$id, "10.1002/psp4.70023")
  expect_equal(p("https://ascpt.onlinelibrary.wiley.com/doi/10.1002%2Fpsp4.70023/abstract")$id, "10.1002/psp4.70023")
  expect_equal(p("PMID: 38123456"), list(type = "pmid", id = "38123456"))
  expect_equal(p("https://pubmed.ncbi.nlm.nih.gov/38123456/")$id, "38123456")
  expect_equal(p("https://example.org/files/model.ctl")$type, "file")
  expect_equal(p("https://example.org/article/drug-x")$type, "page")
  expect_error(p("drug X paper"), "Give a DOI")
})

test_that("Word files are read (also NONMEM code inside them)", {
  doc <- make_docx(tempfile(fileext = ".docx"), c("Final model: one compartment.", "CL &amp; V scale with weight."))
  m <- MVPapp:::read_model_file(doc)
  expect_equal(m$kind, "document")
  expect_match(m$text, "Final model: one compartment.\nCL & V scale with weight.", fixed = TRUE)
  expect_match(m$text, "CL | 3.5", fixed = TRUE)                     # table cells
  nm <- make_docx(tempfile(fileext = ".docx"), readLines(test_path("fixtures", "run1.ctl")))
  m2 <- MVPapp:::read_model_file(nm)
  expect_equal(m2$kind, "nonmem")
  expect_true(m2$embedded)                                           # translated by the AI model, not nonmem2mrgsolve
  pr <- mvp_translation_prompt(nm, ext_file = test_path("fixtures", "run1.ext"))
  expect_match(pr$user, "<final_estimates", fixed = TRUE)
  expect_error(MVPapp:::read_model_file(tempfile(fileext = ".doc")), "File not found")
})

test_that("an open-access paper comes with its text and supplementary model files", {
  fx <- epmc_fixtures()
  local_mocked_bindings(fetch_url = mock_fetch(fx))
  out <- tempfile("paper")
  paper <- mvp_fetch_paper("https://doi.org/10.1002/psp4.99999", dir = out)
  expect_s3_class(paper, "mvp_paper")
  expect_equal(paper$title, "Population PK of drug X & its dosing in children")
  expect_equal(c(paper$doi, paper$pmcid), c("10.1002/psp4.99999", "PMC7654321"))
  expect_true(paper$open_access)
  # the study design is in the text; references and authors are not
  expect_match(paper$text, "## Methods", fixed = TRUE)
  expect_match(paper$text, "100 mg once daily for 14 days", fixed = TRUE)
  expect_match(paper$text, "8 and 24 h after dosing", fixed = TRUE)
  expect_match(paper$text, "CL (L/h) | 3.5", fixed = TRUE)
  expect_false(grepl("should not appear|A. Author", paper$text))
  expect_true(file.exists(file.path(out, "paper.txt")))
  # supplementary files, classified
  f <- paper$files
  expect_equal(f$kind[f$file == "supplementary/run1.ctl"], "NONMEM model")
  expect_equal(f$kind[f$file == "supplementary/run1.ext"], "NONMEM estimates (.ext)")
  expect_equal(f$kind[f$file == "supplementary/Supplement S2.docx"], "NONMEM model")
  expect_equal(f$kind[f$file == "supplementary/data.csv"], "data")
  expect_equal(f$kind[1], "NONMEM model")                            # models listed first
  expect_true(all(file.exists(f$path)))
  expect_output(print(paper), "PMC7654321, open access")
  # the control stream loads as any NONMEM file (its .ext is next to it)
  expect_equal(MVPapp:::find_ext_file(f$path[f$file == "supplementary/run1.ctl"]), f$path[f$file == "supplementary/run1.ext"])
})

test_that("failures are explained, not fatal", {
  fx <- epmc_fixtures()
  local_mocked_bindings(fetch_url = function(url, dest, ...) FALSE)      # no network
  p <- mvp_fetch_paper("10.1002/psp4.99999", dir = tempfile())
  expect_true(is.na(p$text))
  expect_match(paste(p$notes, collapse = " "), "could not be reached")
  expect_match(paste(p$notes, collapse = " "), "Download the PDF and the supplementary files yourself")
  local_mocked_bindings(fetch_url = mock_fetch(fx, fail = c("fullTextXML", "supplementaryFiles")))  # not open access
  p2 <- mvp_fetch_paper("PMC7654321", dir = tempfile())
  expect_match(paste(p2$notes, collapse = " "), "not available from Europe PMC")
  expect_equal(nrow(p2$files), 0)
})

test_that("an unreachable Europe PMC fails fast and says what to do instead (#94)", {
  urls <- character(); timeouts <- numeric()
  local_mocked_bindings(fetch_url = function(url, dest, timeout = 300) {
    urls <<- c(urls, url); timeouts <<- c(timeouts, timeout); FALSE
  })
  p <- mvp_fetch_paper("PMC7654321", dir = tempfile())
  expect_length(urls, 1)                                             # no full-text or supplementary downloads
  expect_lte(timeouts[1], 30)                                        # the first request has a short timeout
  notes <- paste(p$notes, collapse = " ")
  expect_match(notes, "could not be reached")
  expect_match(notes, "read the open-access paper with your own web tools")
})

test_that("a link to a model file is downloaded and classified", {
  local_mocked_bindings(fetch_url = mock_fetch(epmc_fixtures()))
  p <- mvp_fetch_paper("https://example.org/files/model.ctl", dir = tempfile())
  expect_equal(p$files$kind, "NONMEM model")
  expect_error(mvp_fetch_paper("https://example.org/files/missing.cpp", dir = tempfile()), "Could not download")
})

test_that("the MCP tool returns the files, next steps and the paper text", {
  skip_if_not_installed("ellmer")
  local_mocked_bindings(fetch_url = mock_fetch(epmc_fixtures()))
  out <- tempfile("mcp-out")
  tools <- mvp_mcp_tools(output_dir = out)
  names(tools) <- vapply(tools, function(t) t@name, character(1))
  res <- tools$mvp_fetch_paper(source = "PMC7654321")
  expect_match(res, "Paper: Population PK of drug X & its dosing in children (DOI 10.1002/psp4.99999), PMC7654321, open access", fixed = TRUE)
  expect_match(res, "supplementary/run1.ctl\\s+NONMEM model")
  expect_match(res, "mvp_load_model(model_file = <its path>) and, for NONMEM, ext_file", fixed = TRUE)
  expect_match(res, "=== Paper text ===", fixed = TRUE)
  expect_match(res, "100 mg once daily for 14 days", fixed = TRUE)
  expect_true(dir.exists(file.path(out, "papers", "PMC7654321")))
  short <- tools$mvp_fetch_paper(source = "PMC7654321", max_chars = 50)
  expect_match(short, "first 50 characters; full text in", fixed = TRUE)
})
