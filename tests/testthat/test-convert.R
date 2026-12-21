mini <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
ncit <- read_obo(system.file("extdata", "ncit-neoplasm-excerpt.obo.gz", package = "obor"))
hp <- read_obo(system.file("extdata", "hp-neoplasm-excerpt.obo.gz", package = "obor"))

test_that("as_simona builds the is_a DAG child -> parent", {
    skip_if_not_installed("simona")
    dag <- as_simona(mini)
    expect_s4_class(dag, "ontology_DAG")
    expect_setequal(simona::dag_all_terms(dag), c("MINI:0000001", "MINI:0000002", "MINI:0000003"))
    expect_identical(simona::dag_root(dag), "MINI:0000001")
    expect_identical(simona::dag_parents(dag, "MINI:0000003"), "MINI:0000002")
    expect_identical(
        simona::mcols(dag)[simona::dag_all_terms(dag), "name"],
        c("neoplasm", "carcinoma", "lung carcinoma")
    )
    expect_identical(methods::slot(dag, "alternative_terms")[["MINI:0000020"]], "MINI:0000002")
    expect_identical(methods::slot(dag, "alternative_terms")[["MINI:0000005"]], "MINI:0000003")
    expect_error(as_simona(mini, "nope"), "no edges with relation nope")
})

test_that("as_simona adds simona's super root over several roots", {
    skip_if_not_installed("simona")
    expect_message(dag <- as_simona(mini, c("is_a", "part_of")), "super root")
    expect_identical(simona::dag_root(dag), "~~all~~")
    expect_setequal(simona::dag_children(dag, "~~all~~"), c("MINI:0000001", "MINI:0000004"))
    expect_identical(simona::mcols(dag)["~~all~~", "id"], "~~all~~")
})

test_that("as_simona drops obsolete terms and edges leaving the term table", {
    skip_if_not_installed("simona")
    # NCIt's obsolete terms are is_a "Retired Concept" (NCIT:C28428)
    obsolete <- terms(ncit)$id[terms(ncit)$is_obsolete]
    expect_true(any(edges(ncit)$from %in% obsolete))
    dag <- as_simona(ncit, verbose = FALSE)
    # 1698 terms - 10 obsolete - Retired Concept (left without edges) + super root
    expect_identical(simona::dag_n_terms(dag), 1688L)
    expect_false("NCIT:C28428" %in% simona::dag_all_terms(dag))
    expect_false(any(obsolete %in% simona::dag_all_terms(dag)))
    expect_setequal(simona::dag_parents(dag, "NCIT:C4878"), c("NCIT:C2916", "NCIT:C7377"))

    # the HP excerpt cuts is_a edges to parents outside it
    expect_true(any(!edges(hp)$to %in% terms(hp)$id))
    dag <- as_simona(hp)
    expect_identical(simona::dag_root(dag), "HP:0002664")
    expect_identical(simona::dag_n_terms(dag), n_terms(hp))
})

test_that("convert() dispatches to as_simona once simona is loaded", {
    skip_if_not_installed("simona")
    loadNamespace("simona")
    dag <- S7::convert(mini, simona::ontology_DAG)
    expect_identical(simona::dag_all_terms(dag), simona::dag_all_terms(as_simona(mini)))
})

test_that("as_ontology_index keeps every term, names and obsolete flags", {
    skip_if_not_installed("ontologyIndex")
    oi <- as_ontology_index(mini)
    expect_s3_class(oi, "ontology_index")
    # get_ontology() also indexes the part_of [Typedef] as a term
    ref <- ontologyIndex::get_ontology(system.file("extdata", "mini.obo", package = "obor"))
    for (p in c("id", "name", "parents", "children", "obsolete")) {
        expect_identical(oi[[p]], ref[[p]][terms(mini)$id], label = p)
    }
    expect_identical(oi$ancestors, lapply(ref$ancestors[terms(mini)$id], unname))
    expect_identical(
        as_ontology_index(mini, c("is_a", "part_of"))$parents[["MINI:0000003"]],
        c("MINI:0000002", "MINI:0000004")
    )

    oi <- as_ontology_index(ncit)
    expect_identical(names(oi$parents), terms(ncit)$id)
    expect_identical(oi$parents[["NCIT:C4878"]], c("NCIT:C2916", "NCIT:C7377"))
    expect_identical(oi$name[["NCIT:C4878"]], "Lung Carcinoma")
    expect_identical(sum(oi$obsolete), 10L)
    expect_identical(unname(oi$obsolete), terms(ncit)$is_obsolete)
    expect_no_warning(as_ontology_index(hp))
    expect_identical(
        S7::convert(mini, S7::new_S3_class("ontology_index"))$parents,
        as_ontology_index(mini)$parents
    )
})

test_that("as_bioc_dataframes returns one DataFrame per table", {
    skip_if_not_installed("S4Vectors")
    dfs <- as_bioc_dataframes(mini)
    expect_named(dfs, c(
        "terms", "edges", "synonyms", "xrefs", "alt_ids", "subsets",
        "replacements", "typedefs"
    ))
    for (p in names(dfs)) {
        expect_s4_class(dfs[[p]], "DataFrame")
        accessor <- if (p == "terms") terms else getExportedValue("obor", p)
        expect_identical(as.data.frame(dfs[[p]]), accessor(mini), label = p)
    }
})

test_that("missing suggested packages give an install hint", {
    expect_error(obor:::.check_installed("notapkg"), 'BiocManager::install\\("notapkg"\\)')
})
