test_that("Ontology validates terms", {
    expect_error(Ontology(terms = data.frame(x = 1)), "'id' column")
    expect_error(Ontology(terms = data.frame(id = c("a", "a"))), "unique")
    expect_error(
        Ontology(terms = data.frame(id = "a"), edges = data.frame(x = 1)),
        "'from' and 'to'"
    )
    ont <- Ontology(terms = data.frame(id = c("a", "b")))
    expect_identical(ont@n_terms, 2L)
    expect_identical(ont@n_edges, 0L)
})

test_that("computed properties are read-only", {
    ont <- Ontology(terms = data.frame(id = "a"))
    expect_error(ont@n_terms <- 3L)
})

test_that("print summarizes the tables", {
    ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
    expect_output(print(ont), "<Ontology> mini 2026-12-21")
    expect_output(print(ont), "@terms +5 rows")
})
