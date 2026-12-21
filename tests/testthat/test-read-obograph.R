mini_obo <- system.file("extdata", "mini.obo", package = "obor")
mini_json <- system.file("extdata", "mini.json", package = "obor")

test_that("read_obograph matches read_obo on the same ontology", {
    obo <- read_obo(mini_obo)
    json <- read_obograph(mini_json)
    for (p in c(
        "terms", "edges", "synonyms", "xrefs", "alt_ids", "subsets",
        "replacements"
    )) {
        expect_identical(S7::prop(json, p), S7::prop(obo, p), label = p)
    }
    # OBO Graphs has no transitivity/symmetry flags
    cols <- c("id", "name", "is_obsolete")
    expect_identical(json@typedefs[cols], obo@typedefs[cols])
    expect_identical(json@typedefs$is_transitive, NA)
    expect_identical(json@typedefs$is_symmetric, NA)
    for (tag in c("ontology", "data-version", "format-version", "default-namespace", "remark")) {
        expect_identical(json@header[[tag]], obo@header[[tag]], label = tag)
    }
})

test_that("gzipped JSON is detected from content", {
    gz <- tempfile(fileext = ".json.gz")
    on.exit(unlink(gz))
    con <- gzfile(gz, "wb")
    writeLines(readLines(mini_json), con)
    close(con)
    expect_identical(read_obograph(gz)@terms, read_obograph(mini_json)@terms)
})

test_that("tables and include_obsolete narrow the result", {
    ont <- read_obograph(mini_json, tables = "edges", include_obsolete = FALSE)
    expect_identical(ont@n_terms, 4L)
    expect_identical(ont@n_edges, 3L)
    expect_identical(nrow(ont@synonyms), 0L)
    expect_named(ont@synonyms, c("id", "synonym", "scope", "type"))
})

test_that("multi-graph documents warn and bad JSON errors", {
    two <- tempfile(fileext = ".json")
    on.exit(unlink(two))
    writeLines(
        '{"graphs": [{"id": "a", "nodes": [{"id": "X:1", "type": "CLASS"}]}, {"id": "b"}]}',
        two
    )
    expect_warning(ont <- read_obograph(two), "2 graphs")
    expect_identical(ont@terms$id, "X:1")

    writeLines('{"graphs": [', two)
    expect_error(read_obograph(two), "invalid JSON")
    expect_error(read_obograph("no/such/file.json"), "file not found")
})
