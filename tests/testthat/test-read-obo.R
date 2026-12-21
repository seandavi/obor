mini <- system.file("extdata", "mini.obo", package = "obor")

test_that("read_obo fills every table", {
    ont <- read_obo(mini)
    expect_s3_class(terms(ont), "data.frame")
    expect_identical(n_terms(ont), 5L)
    expect_identical(terms(ont)$name[1:2], c("neoplasm", "carcinoma"))
    expect_identical(terms(ont)$definition[1], "An abnormal mass of tissue.")
    expect_identical(terms(ont)$namespace[c(1, 3)], c("mini", "disease"))
    expect_identical(terms(ont)$is_obsolete, c(FALSE, FALSE, FALSE, FALSE, TRUE))

    expect_identical(n_edges(ont), 3L)
    expect_identical(edges(ont)$relation, c("is_a", "is_a", "part_of"))
    expect_identical(edges(ont)$to[3], "MINI:0000004")

    expect_identical(synonyms(ont)$scope, c("EXACT", "EXACT"))
    expect_identical(synonyms(ont)$type, c(NA, "abbrev"))
    expect_setequal(xrefs(ont)$source, c("term", "definition"))
    expect_identical(xrefs(ont)$description[xrefs(ont)$xref == "NCIT:C3262"], "Neoplasm")
    expect_identical(alt_ids(ont)$alt_id, "MINI:0000020")
    expect_identical(subsets(ont)$subset, "slim")
    expect_identical(replacements(ont)$kind, c("replaced_by", "consider"))
    expect_true(typedefs(ont)$is_transitive)

    expect_identical(header(ont)$ontology, "mini")
    expect_identical(header(ont)[["data-version"]], "2026-12-21")
})

test_that("gzip input is detected from content", {
    gz <- system.file("extdata", "mini.obo.gz", package = "obor")
    expect_identical(terms(read_obo(gz)), terms(read_obo(mini)))
})

test_that("tables and include_obsolete narrow the result", {
    ont <- read_obo(mini, tables = "edges", include_obsolete = FALSE)
    expect_identical(n_terms(ont), 4L)
    expect_identical(n_edges(ont), 3L)
    expect_identical(nrow(synonyms(ont)), 0L)
    expect_named(synonyms(ont), c("id", "synonym", "scope", "type"))
    expect_identical(n_edges(read_obo(mini, tables = character())), 0L)
    expect_error(read_obo(mini, tables = "nope"))
})

test_that("malformed frames error when strict and warn otherwise", {
    bad <- test_path("fixtures", "bad.obo")
    expect_error(read_obo(bad), "24:")
    expect_warning(ont <- read_obo(bad, strict = FALSE), "skipped 1 malformed frame")
    expect_false("MINI:0000002" %in% terms(ont)$id)
    expect_identical(n_terms(ont), 4L)
})

test_that("missing files give a clear error", {
    expect_error(read_obo("no/such/file.obo"), "file not found")
})

test_that("threaded parsing gives the same result", {
    a <- read_obo(mini)
    b <- read_obo(mini, threads = 4L)
    expect_identical(terms(b), terms(a))
    expect_identical(edges(b), edges(a))
    expect_warning(
        read_obo(test_path("fixtures", "bad.obo"), strict = FALSE, threads = 2L),
        "skipped 1"
    )
    expect_error(read_obo(mini, threads = -1L))
})
