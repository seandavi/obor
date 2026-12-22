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
    cols <- c("id", "name", "curie", "is_obsolete")
    expect_identical(ont_typedefs(json)[cols], ont_typedefs(obo)[cols])
    expect_identical(ont_typedefs(json)$is_transitive, NA)
    expect_identical(ont_typedefs(json)$is_symmetric, NA)
    for (tag in c("ontology", "data-version", "format-version", "default-namespace", "remark")) {
        expect_identical(ont_header(json)[[tag]], ont_header(obo)[[tag]], label = tag)
    }
})

test_that("gzipped JSON is detected from content", {
    gz <- tempfile(fileext = ".json.gz")
    on.exit(unlink(gz))
    con <- gzfile(gz, "wb")
    writeLines(readLines(mini_json), con)
    close(con)
    expect_identical(ont_terms(read_obograph(gz)), ont_terms(read_obograph(mini_json)))
})

test_that("tables and include_obsolete narrow the result", {
    ont <- read_obograph(mini_json, tables = "edges", include_obsolete = FALSE)
    expect_identical(ont_n_terms(ont), 4L)
    expect_identical(ont_n_edges(ont), 3L)
    expect_identical(nrow(ont_synonyms(ont)), 0L)
    expect_named(ont_synonyms(ont), c("id", "synonym", "scope", "type"))
})

test_that("multi-graph documents warn and bad JSON errors", {
    two <- tempfile(fileext = ".json")
    on.exit(unlink(two))
    writeLines(
        '{"graphs": [{"id": "a", "nodes": [{"id": "X:1", "type": "CLASS"}]}, {"id": "b"}]}',
        two
    )
    expect_warning(ont <- read_obograph(two), "2 graphs")
    expect_identical(ont_terms(ont)$id, "X:1")

    writeLines('{"graphs": [', two)
    expect_error(read_obograph(two), "invalid JSON")
    expect_error(read_obograph("no/such/file.json"), "file not found")
})
