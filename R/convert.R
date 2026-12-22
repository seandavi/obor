# Assisted-by: Claude (Anthropic). See "AI use" in README.md.

#' Convert an Ontology to a simona DAG
#'
#' Builds a [simona::ontology_DAG][simona::create_ontology_DAG] from the
#' edges of `x`, for semantic similarity and DAG algorithms in 'simona'.
#'
#' * Only edges whose `relation` is in `relations` are used. OBO edges run
#'   from child (`from`) to parent (`to`).
#' * Obsolete terms, and edges to terms outside the term table (e.g. imports), are
#'   dropped. Terms without any of the selected edges are not in the DAG.
#' * If more than one term has no parent (GO has one root per namespace), simona
#'   adds a super root `"~~all~~"` above them and says so unless
#'   `verbose = FALSE`.
#' * Term `id`, `name`, `namespace` and `definition` become the DAG's
#'   `mcols()`; alternative ids and `replaced_by` replacements become its
#'   alternative terms.
#'
#' `S7::convert(x, simona::ontology_DAG)` calls `as_simona(x)` once simona is
#' loaded.
#'
#' @param x An [Ontology].
#' @param relations Edge relations to keep, e.g. `c("is_a", "part_of")`. A
#'   relation can be given by its `id`, `curie` or `name` in
#'   [ont_typedefs()], whichever the file uses for its edges:
#'   `"part_of"` also finds `BFO:0000050` edges, and the reverse. A relation
#'   without any edges gives a warning.
#' @param ... Passed on to [simona::create_ontology_DAG()], e.g.
#'   `verbose = FALSE` or `remove_cyclic_paths = TRUE`.
#' @returns An `ontology_DAG` object.
#' @export
#' @examplesIf requireNamespace("simona", quietly = TRUE)
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' dag <- as_simona(ont)
#' simona::dag_ancestors(dag, "MINI:0000003")
as_simona <- function(x, relations = "is_a", ...) {
    .check_installed("simona")
    stopifnot(S7::S7_inherits(x, Ontology), is.character(relations))
    live <- ont_terms(x)$id[!ont_terms(x)$is_obsolete]
    e <- .edges_with(x, relations, warn_if_none = FALSE)
    e <- e[e$from %in% live & e$to %in% live, ]
    if (!nrow(e)) {
        stop("no edges with relation ", paste(relations, collapse = ", "), call. = FALSE)
    }
    h <- ont_header(x)
    replaced <- ont_replacements(x)[ont_replacements(x)$kind == "replaced_by", ]
    dag <- simona::create_ontology_DAG(
        parents = e$to, children = e$from, relations = e$relation,
        source = paste(c(h[["ontology"]], h[["data-version"]]), collapse = ", "),
        alternative_terms = structure(
            c(ont_alt_ids(x)$id, replaced$replacement),
            names = c(ont_alt_ids(x)$alt_id, replaced$id)
        ),
        ...
    )
    cols <- c("id", "name", "namespace", "definition")
    meta <- ont_terms(x)[match(simona::dag_all_terms(dag), ont_terms(x)$id), cols]
    meta$id <- simona::dag_all_terms(dag) # the super root, if any
    simona::mcols(dag) <- meta
    dag
}

#' Convert an Ontology to an ontologyIndex
#'
#' Builds an [ontologyIndex::ontology_index()] from the terms and edges of
#' `x`. Every term, obsolete ones included, is in the index, with its `name`
#' and `obsolete` flag; `parents` comes from the edges whose `relation` is in
#' `relations`. Edges to terms outside the term table (e.g. imports) are dropped,
#' as `ontology_index()` requires.
#'
#' `S7::convert(x, S7::new_S3_class("ontology_index"))` calls
#' `as_ontology_index(x)`.
#'
#' @inheritParams as_simona
#' @param ... Further term properties for [ontologyIndex::ontology_index()],
#'   each a vector or list with one element per row of `ont_terms(x)`.
#' @returns An `ontology_index` object.
#' @export
#' @examplesIf requireNamespace("ontologyIndex", quietly = TRUE)
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' oi <- as_ontology_index(ont)
#' ontologyIndex::get_ancestors(oi, "MINI:0000003")
as_ontology_index <- function(x, relations = "is_a", ...) {
    .check_installed("ontologyIndex")
    stopifnot(S7::S7_inherits(x, Ontology), is.character(relations))
    ids <- ont_terms(x)$id
    e <- .edges_with(x, relations)
    e <- e[e$to %in% ids, ]
    h <- ont_header(x)
    ontologyIndex::ontology_index(
        parents = split(e$to, factor(e$from, levels = ids)),
        id = ids,
        name = ont_terms(x)$name,
        obsolete = ont_terms(x)$is_obsolete,
        version = paste0(names(h), ": ", vapply(h, paste, "", collapse = " ")),
        ...
    )
}

#' Convert an Ontology to Bioconductor DataFrames
#'
#' @inheritParams as_simona
#' @returns A named list of [S4Vectors::DataFrame]s, one per table of `x`
#'   (`terms`, `edges`, `synonyms`, `xrefs`, `alt_ids`, `subsets`,
#'   `replacements`, `typedefs`).
#' @export
#' @examplesIf requireNamespace("S4Vectors", quietly = TRUE)
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' as_bioc_dataframes(ont)$terms
as_bioc_dataframes <- function(x) {
    .check_installed("S4Vectors")
    stopifnot(S7::S7_inherits(x, Ontology))
    lapply(.tables(x), S4Vectors::DataFrame, check.names = FALSE)
}

# Edges whose relation is one of `relations`, matched on typedef id, CURIE or name
# (files disagree: GO has part_of, CL has BFO:0000050 named "part of"). The
# `relation` column of the result has the names given in `relations`.
.edges_with <- function(x, relations, warn_if_none = TRUE) {
    e <- ont_edges(x)
    td <- ont_typedefs(x)
    key <- function(s) gsub(" ", "_", s, fixed = TRUE)
    as <- rep(NA_character_, nrow(e))
    for (r in relations) {
        curie <- td$curie[td$id == r | key(td$name) %in% key(r)]
        same <- td$id == r | key(td$name) %in% key(r) |
            td$curie %in% c(r, curie[!is.na(curie)])
        as[is.na(as) & e$relation %in% c(r, td$id[same])] <- r
    }
    e$relation <- as
    e <- unique(e[!is.na(as), ])
    none <- setdiff(relations, e$relation)
    if (length(none) && (nrow(e) || warn_if_none)) {
        warning("no edges with relation ", paste(none, collapse = ", "), call. = FALSE)
    }
    e
}

.check_installed <- function(pkg) {
    if (!requireNamespace(pkg, quietly = TRUE)) {
        stop(sprintf('Install %s: BiocManager::install("%s")', pkg, pkg), call. = FALSE)
    }
}

# convert() targets: ontology_index is S3, so its method can be registered now.
S7::`method<-`(S7::convert, list(Ontology, S7::new_S3_class("ontology_index")),
    value = function(from, to, ...) as_ontology_index(from, ...)
)

# ponytail: S7 external classes must be S7 classes, so the method for simona's S4
# ontology_DAG is registered from .onLoad when (or once) simona is loaded.
.register_simona_convert <- function(...) {
    S7::`method<-`(S7::convert, list(Ontology, simona::ontology_DAG),
        value = function(from, to, ...) as_simona(from, ...)
    )
}
