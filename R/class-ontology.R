#' An ontology as normalized tables
#'
#' `Ontology` holds one ontology as a set of data frames that share the term
#' `id` as a key. Objects are usually created by [read_obo()].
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
#' @section Computed properties:
#' `@n_terms` and `@n_edges` are read-only row counts.
#'
#' @returns An `Ontology` object.
#' @export
#' @examples
#' ont <- read_obo(system.file("extdata", "mini.obo", package = "obor"))
#' ont
#' ont@n_terms
#' head(ont@edges)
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
        typedefs = S7::class_data.frame,
        n_terms = S7::new_property(getter = function(self) nrow(self@terms)),
        n_edges = S7::new_property(getter = function(self) nrow(self@edges))
    ),
    validator = function(self) {
        if (!"id" %in% names(self@terms)) {
            return("@terms must have an 'id' column")
        }
        if (anyDuplicated(self@terms$id)) {
            return("@terms$id must be unique")
        }
        # Edge targets may be outside @terms (imports), so only check the columns.
        if (nrow(self@edges) && !all(c("from", "to") %in% names(self@edges))) {
            return("@edges must have 'from' and 'to' columns")
        }
        NULL
    }
)

# The data frame properties of an Ontology.
.ontology_tables <- c(
    "terms", "edges", "synonyms", "xrefs", "alt_ids", "subsets",
    "replacements", "typedefs"
)

S7::method(print, Ontology) <- function(x, ...) {
    h <- x@header
    title <- c(h[["ontology"]], h[["data-version"]])
    cat("<Ontology>", paste(title, collapse = " "), "\n")
    n <- vapply(.ontology_tables, function(p) nrow(S7::prop(x, p)), integer(1))
    cat(sprintf("  @%-12s %s rows\n", .ontology_tables, format(n, big.mark = ",")), sep = "")
    invisible(x)
}
