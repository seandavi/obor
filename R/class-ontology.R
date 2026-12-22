# Assisted-by: Claude (Anthropic). See "AI use" in README.md.

#' An ontology as normalized tables
#'
#' `Ontology` holds one ontology as a set of data frames that share the term
#' `id` as a key. Objects are usually created by [read_obo()] or
#' [read_obograph()], and read with the [accessor functions][ontology-accessors].
#'
#' The class is registered with S4 as `"obor::Ontology"`, so S4 classes can
#' use it as a slot type: `setClass("A", slots = c(ont = "obor::Ontology"))`.
#'
#' @param header Named list of character vectors, one per OBO header tag
#'   (`format-version`, `data-version`, `ontology`, `default-namespace`,
#'   `remark`, ...).
#' @param terms Data frame with one row per term: `id`, `name`, `namespace`,
#'   `definition`, `comment`, `is_obsolete`.
#' @param edges Data frame of `is_a` and `relationship` edges: `from`, `to`,
#'   `relation` (`"is_a"` or the relation id, e.g. `"part_of"`).
#' @param synonyms Data frame: `id`, `synonym`, `scope` (`EXACT`, `BROAD`,
#'   `NARROW`, `RELATED`), `type`.
#' @param xrefs Data frame: `id`, `xref`, `description`, `source` (`"term"`
#'   for `xref:` lines, `"definition"` for definition references).
#' @param alt_ids Data frame: `id`, `alt_id`.
#' @param subsets Data frame: `id`, `subset`.
#' @param replacements Data frame of suggested replacements for obsolete
#'   terms: `id`, `replacement`, `kind` (`"replaced_by"` or `"consider"`).
#' @param typedefs Data frame of relation definitions: `id`, `name`,
#'   `namespace`, `is_transitive`, `is_symmetric`, `is_obsolete`.
#'
#' @returns An `Ontology` object.
#' @export
#' @examples
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' ont
#' n_terms(ont)
#' head(edges(ont))
Ontology <- S7::new_class("Ontology",
    package = "obor",
    properties = list(
        header = S7::class_list,
        terms = S7::new_property(S7::class_data.frame,
            default = quote(data.frame(id = character()))
        ),
        edges = S7::class_data.frame,
        synonyms = S7::class_data.frame,
        xrefs = S7::class_data.frame,
        alt_ids = S7::class_data.frame,
        subsets = S7::class_data.frame,
        replacements = S7::class_data.frame,
        typedefs = S7::class_data.frame
    ),
    validator = function(self) {
        if (!"id" %in% names(self@terms)) {
            return("`terms` must have an 'id' column")
        }
        if (anyDuplicated(self@terms$id)) {
            return("`terms$id` must be unique")
        }
        # Edge targets may be outside terms (imports), so only check the columns.
        if (nrow(self@edges) && !all(c("from", "to") %in% names(self@edges))) {
            return("`edges` must have 'from' and 'to' columns")
        }
        NULL
    }
)

# Lets S4 classes (e.g. Bioconductor containers) hold an Ontology in a slot,
# as class "obor::Ontology". This defines an S4 class in the namespace.
#' @importFrom methods setClass
S7::S4_register(Ontology)

# The data frame properties of an Ontology.
.ontology_tables <- c(
    "terms", "edges", "synonyms", "xrefs", "alt_ids", "subsets",
    "replacements", "typedefs"
)

# All tables of an Ontology as a named list.
.tables <- function(x) S7::props(x, .ontology_tables)

#' Access the parts of an Ontology
#'
#' These functions are the interface to an [Ontology]: use them rather than
#' `@`, which reaches into the class's internal representation.
#'
#' `terms()` is [stats::terms()], re-exported with a method for `Ontology`, so
#' model formulas keep working.
#' The other functions are S7 generics exported by obor. Some packages, such as
#' 'graph' and 'igraph', export an unrelated `edges()`; if one is attached after
#' obor, call `obor::edges()`.
#'
#' The accessors are read-only. To change a table, build a new object with
#' [Ontology()].
#'
#' @param x An [Ontology].
#' @param ... Not used by the methods for `Ontology`.
#' @returns
#' * `terms()`: data frame with one row per term: `id`, `name`, `namespace`,
#'   `definition`, `comment`, `is_obsolete`.
#' * `edges()`: data frame of `is_a` and `relationship` edges: `from`, `to`,
#'   `relation`.
#' * `synonyms()`: data frame: `id`, `synonym`, `scope`, `type`.
#' * `xrefs()`: data frame: `id`, `xref`, `description`, `source`.
#' * `alt_ids()`: data frame: `id`, `alt_id`.
#' * `subsets()`: data frame: `id`, `subset`.
#' * `replacements()`: data frame of suggested replacements for obsolete terms:
#'   `id`, `replacement`, `kind`.
#' * `typedefs()`: data frame of relation definitions: `id`, `name`,
#'   `namespace`, `is_transitive`, `is_symmetric`, `is_obsolete`.
#' * `header()`: named list of character vectors, one per header tag.
#' * `n_terms()`, `n_edges()`: integer row counts of `terms()` and `edges()`.
#'
#' [Ontology] describes the columns in more detail.
#' @seealso [read_obo()], [as_bioc_dataframes()]
#' @name ontology-accessors
#' @examples
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' terms(ont)
#' edges(ont)
#' synonyms(ont)
#' xrefs(ont)
#' alt_ids(ont)
#' subsets(ont)
#' replacements(ont)
#' typedefs(ont)
#' header(ont)[["data-version"]]
#' n_terms(ont)
#' n_edges(ont)
NULL

#' @rdname ontology-accessors
#' @aliases terms
#' @usage
#' # method for stats::terms()
#' # terms(x, ...)
#'
#' @importFrom stats terms
#' @rawNamespace export(terms)
#' @name terms
NULL
S7::method(terms, Ontology) <- function(x, ...) x@terms

#' @rdname ontology-accessors
#' @export
edges <- S7::new_generic("edges", "x")
S7::method(edges, Ontology) <- function(x, ...) x@edges

#' @rdname ontology-accessors
#' @export
synonyms <- S7::new_generic("synonyms", "x")
S7::method(synonyms, Ontology) <- function(x, ...) x@synonyms

#' @rdname ontology-accessors
#' @export
xrefs <- S7::new_generic("xrefs", "x")
S7::method(xrefs, Ontology) <- function(x, ...) x@xrefs

#' @rdname ontology-accessors
#' @export
alt_ids <- S7::new_generic("alt_ids", "x")
S7::method(alt_ids, Ontology) <- function(x, ...) x@alt_ids

#' @rdname ontology-accessors
#' @export
subsets <- S7::new_generic("subsets", "x")
S7::method(subsets, Ontology) <- function(x, ...) x@subsets

#' @rdname ontology-accessors
#' @export
replacements <- S7::new_generic("replacements", "x")
S7::method(replacements, Ontology) <- function(x, ...) x@replacements

#' @rdname ontology-accessors
#' @export
typedefs <- S7::new_generic("typedefs", "x")
S7::method(typedefs, Ontology) <- function(x, ...) x@typedefs

#' @rdname ontology-accessors
#' @export
header <- S7::new_generic("header", "x")
S7::method(header, Ontology) <- function(x, ...) x@header

#' @rdname ontology-accessors
#' @export
n_terms <- S7::new_generic("n_terms", "x")
S7::method(n_terms, Ontology) <- function(x, ...) nrow(x@terms)

#' @rdname ontology-accessors
#' @export
n_edges <- S7::new_generic("n_edges", "x")
S7::method(n_edges, Ontology) <- function(x, ...) nrow(x@edges)

S7::method(print, Ontology) <- function(x, ...) {
    h <- header(x)
    title <- c(h[["ontology"]], h[["data-version"]])
    cat("<Ontology>", paste(title, collapse = " "), "\n")
    n <- vapply(.tables(x), nrow, integer(1))
    cat(sprintf("  %-12s %s rows\n", .ontology_tables, format(n, big.mark = ",")), sep = "")
    invisible(x)
}
