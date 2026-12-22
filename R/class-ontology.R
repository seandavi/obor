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
#' @param typedefs Data frame of relation definitions: `id`, `name`, `curie`,
#'   `namespace`, `is_transitive`, `is_symmetric`, `is_obsolete`. Files name
#'   the same relation differently (`part_of` in GO, `BFO:0000050` in Cell
#'   Ontology); `curie` is the common identifier: the `id` if it is a CURIE,
#'   else the relation's Relation Ontology (`RO:`) or `BFO:` cross-reference,
#'   else `NA`.
#'
#' @returns An `Ontology` object.
#' @export
#' @examples
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' ont
#' ont_n_terms(ont)
#' head(ont_edges(ont))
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
#' The accessors are read-only. To change a table, build a new object with
#' [Ontology()].
#'
#' @param x An [Ontology].
#' @param ... Not used by the methods for `Ontology`.
#' @returns
#' * `ont_terms()`: data frame with one row per term: `id`, `name`, `namespace`,
#'   `definition`, `comment`, `is_obsolete`.
#' * `ont_edges()`: data frame of `is_a` and `relationship` edges: `from`, `to`,
#'   `relation`.
#' * `ont_synonyms()`: data frame: `id`, `synonym`, `scope`, `type`.
#' * `ont_xrefs()`: data frame: `id`, `xref`, `description`, `source`.
#' * `ont_alt_ids()`: data frame: `id`, `alt_id`.
#' * `ont_subsets()`: data frame: `id`, `subset`.
#' * `ont_replacements()`: data frame of suggested replacements for obsolete terms:
#'   `id`, `replacement`, `kind`.
#' * `ont_typedefs()`: data frame of relation definitions: `id`, `name`,
#'   `curie`, `namespace`, `is_transitive`, `is_symmetric`, `is_obsolete`.
#' * `ont_header()`: named list of character vectors, one per header tag.
#' * `ont_n_terms()`, `ont_n_edges()`: integer row counts of `ont_terms()` and `ont_edges()`.
#'
#' [Ontology] describes the columns in more detail.
#' @seealso [read_obo()], [as_bioc_dataframes()]
#' @name ontology-accessors
#' @examples
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' ont_terms(ont)
#' ont_edges(ont)
#' ont_synonyms(ont)
#' ont_xrefs(ont)
#' ont_alt_ids(ont)
#' ont_subsets(ont)
#' ont_replacements(ont)
#' ont_typedefs(ont)
#' ont_header(ont)[["data-version"]]
#' ont_n_terms(ont)
#' ont_n_edges(ont)
NULL

#' @rdname ontology-accessors
#' @export
ont_terms <- S7::new_generic("ont_terms", "x")
S7::method(ont_terms, Ontology) <- function(x, ...) x@terms

#' @rdname ontology-accessors
#' @export
ont_edges <- S7::new_generic("ont_edges", "x")
S7::method(ont_edges, Ontology) <- function(x, ...) x@edges

#' @rdname ontology-accessors
#' @export
ont_synonyms <- S7::new_generic("ont_synonyms", "x")
S7::method(ont_synonyms, Ontology) <- function(x, ...) x@synonyms

#' @rdname ontology-accessors
#' @export
ont_xrefs <- S7::new_generic("ont_xrefs", "x")
S7::method(ont_xrefs, Ontology) <- function(x, ...) x@xrefs

#' @rdname ontology-accessors
#' @export
ont_alt_ids <- S7::new_generic("ont_alt_ids", "x")
S7::method(ont_alt_ids, Ontology) <- function(x, ...) x@alt_ids

#' @rdname ontology-accessors
#' @export
ont_subsets <- S7::new_generic("ont_subsets", "x")
S7::method(ont_subsets, Ontology) <- function(x, ...) x@subsets

#' @rdname ontology-accessors
#' @export
ont_replacements <- S7::new_generic("ont_replacements", "x")
S7::method(ont_replacements, Ontology) <- function(x, ...) x@replacements

#' @rdname ontology-accessors
#' @export
ont_typedefs <- S7::new_generic("ont_typedefs", "x")
S7::method(ont_typedefs, Ontology) <- function(x, ...) x@typedefs

#' @rdname ontology-accessors
#' @export
ont_header <- S7::new_generic("ont_header", "x")
S7::method(ont_header, Ontology) <- function(x, ...) x@header

#' @rdname ontology-accessors
#' @export
ont_n_terms <- S7::new_generic("ont_n_terms", "x")
S7::method(ont_n_terms, Ontology) <- function(x, ...) nrow(x@terms)

#' @rdname ontology-accessors
#' @export
ont_n_edges <- S7::new_generic("ont_n_edges", "x")
S7::method(ont_n_edges, Ontology) <- function(x, ...) nrow(x@edges)

S7::method(print, Ontology) <- function(x, ...) {
    h <- ont_header(x)
    title <- c(h[["ontology"]], h[["data-version"]])
    cat("<Ontology>", paste(title, collapse = " "), "\n")
    n <- vapply(.tables(x), nrow, integer(1))
    cat(sprintf("  %-12s %s rows\n", .ontology_tables, format(n, big.mark = ",")), sep = "")
    invisible(x)
}
