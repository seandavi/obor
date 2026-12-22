test_that("cancer excerpts are valid OBO with their root terms", {
    roots <- c(
        "ncit-neoplasm-excerpt.obo.gz" = "NCIT:C3262",
        "mondo-cancer-excerpt.obo.gz" = "MONDO:0004992",
        "hp-neoplasm-excerpt.obo.gz" = "HP:0002664"
    )
    for (file in names(roots)) {
        path <- system.file("extdata", file, package = "obor")
        expect_identical(nrow(validate_obo(path)), 0L, label = file)
        ids <- ont_terms(read_obo(path, tables = character()))$id
        expect_true(roots[[file]] %in% ids, label = file)
    }
})
