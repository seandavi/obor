test_that("Ontology validates terms", {
    expect_error(Ontology(terms = data.frame(x = 1)), "'id' column")
    expect_error(Ontology(terms = data.frame(id = c("a", "a"))), "unique")
    expect_error(
        Ontology(terms = data.frame(id = "a"), edges = data.frame(x = 1)),
        "'from' and 'to'"
    )
    ont <- Ontology(terms = data.frame(id = c("a", "b")))
    expect_identical(n_terms(ont), 2L)
    expect_identical(n_edges(ont), 0L)
})

test_that("every property has an accessor", {
    ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
    for (p in S7::prop_names(ont)) {
        accessor <- if (p == "terms") stats::terms else getExportedValue("obor", p)
        expect_identical(accessor(ont), S7::prop(ont, p), label = p)
    }
    expect_error(edges(data.frame()), "method")
})

test_that("terms() still works on formulas with obor attached", {
    expect_s3_class(terms(y ~ x), "terms")
})

test_that("print and show summarize the tables", {
    ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
    expect_output(print(ont), "<Ontology> mini 2026-12-21")
    expect_output(print(ont), "  terms +5 rows")
    expect_output(methods::show(ont), "  terms +5 rows")
})

test_that("an Ontology fits in an S4 slot", {
    env <- environment()
    methods::setClass("OntologyHolder", representation(ont = "obor::Ontology"), where = env)
    ont <- Ontology(terms = data.frame(id = "a"))
    expect_true(methods::is(ont, "obor::Ontology"))
    holder <- methods::new("OntologyHolder", ont = ont)
    expect_identical(methods::slot(holder, "ont"), ont)
    expect_true(methods::validObject(holder))
    expect_error(methods::new("OntologyHolder", ont = data.frame(id = "a")), "obor::Ontology")
    methods::removeClass("OntologyHolder", where = env)
})
