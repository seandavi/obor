mini <- system.file("extdata", "mini.obo", package = "obor")

test_that("read_obo fills every table", {
    ont <- read_obo(mini)
    expect_s3_class(ont@terms, "data.frame")
    expect_identical(ont@n_terms, 5L)
    expect_identical(ont@terms$name[1:2], c("neoplasm", "carcinoma"))
    expect_identical(ont@terms$definition[1], "An abnormal mass of tissue.")
    expect_identical(ont@terms$namespace[c(1, 3)], c("mini", "disease"))
    expect_identical(ont@terms$is_obsolete, c(FALSE, FALSE, FALSE, FALSE, TRUE))

    expect_identical(ont@n_edges, 3L)
    expect_identical(ont@edges$relation, c("is_a", "is_a", "part_of"))
    expect_identical(ont@edges$to[3], "MINI:0000004")

    expect_identical(ont@synonyms$scope, c("EXACT", "EXACT"))
    expect_identical(ont@synonyms$type, c(NA, "abbrev"))
    expect_setequal(ont@xrefs$source, c("term", "definition"))
    expect_identical(ont@xrefs$description[ont@xrefs$xref == "NCIT:C3262"], "Neoplasm")
    expect_identical(ont@alt_ids$alt_id, "MINI:0000020")
    expect_identical(ont@subsets$subset, "slim")
    expect_identical(ont@replacements$kind, c("replaced_by", "consider"))
    expect_true(ont@typedefs$is_transitive)

    expect_identical(ont@header$ontology, "mini")
    expect_identical(ont@header[["data-version"]], "2026-12-21")
})

test_that("gzip input is detected from content", {
    gz <- system.file("extdata", "mini.obo.gz", package = "obor")
    expect_identical(read_obo(gz)@terms, read_obo(mini)@terms)
})

test_that("tables and include_obsolete narrow the result", {
    ont <- read_obo(mini, tables = "edges", include_obsolete = FALSE)
    expect_identical(ont@n_terms, 4L)
    expect_identical(ont@n_edges, 3L)
    expect_identical(nrow(ont@synonyms), 0L)
    expect_named(ont@synonyms, c("id", "synonym", "scope", "type"))
    expect_identical(read_obo(mini, tables = character())@n_edges, 0L)
    expect_error(read_obo(mini, tables = "nope"))
})

test_that("malformed frames error when strict and warn otherwise", {
    bad <- test_path("fixtures", "bad.obo")
    expect_error(read_obo(bad), "24:")
    expect_warning(ont <- read_obo(bad, strict = FALSE), "skipped 1 malformed frame")
    expect_false("MINI:0000002" %in% ont@terms$id)
    expect_identical(ont@n_terms, 4L)
})

test_that("missing files give a clear error", {
    expect_error(read_obo("no/such/file.obo"), "file not found")
})

test_that("threaded parsing gives the same result", {
    a <- read_obo(mini)
    b <- read_obo(mini, threads = 4L)
    expect_identical(b@terms, a@terms)
    expect_identical(b@edges, a@edges)
    expect_warning(
        read_obo(test_path("fixtures", "bad.obo"), strict = FALSE, threads = 2L),
        "skipped 1"
    )
    expect_error(read_obo(mini, threads = -1L))
})
