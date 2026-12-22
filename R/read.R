# Assisted-by: Claude (Anthropic). See "AI use" in README.md.

#' Read an OBO 1.4 ontology
#'
#' Parses an OBO flat file with the Rust `fastobo` parser and returns its
#' terms, edges, synonyms and cross-references as data frames in an
#' [Ontology] object. Gzip-compressed files are detected from their contents
#' and decompressed while parsing.
#'
#' @param path Path or URL of an `.obo` or `.obo.gz` file. URLs are
#'   downloaded to a temporary file first.
#' @param tables Which tables to fill: `"all"` or any of `"edges"`,
#'   `"synonyms"`, `"xrefs"`, `"alt_ids"`, `"subsets"`, `"replacements"`,
#'   `"typedefs"`. `terms` and `header` are always filled; the others come
#'   back with zero rows when not requested.
#' @param include_obsolete Keep obsolete terms (flagged by `is_obsolete`)?
#'   The default `TRUE` keeps their `replaced_by` and `consider` rows in
#'   `ont_replacements()` meaningful.
#' @param strict If `TRUE` (the default), the first malformed frame is an
#'   error. If `FALSE`, malformed frames are skipped with a warning.
#' @param threads Number of parser threads. `1L` parses sequentially, `0L`
#'   uses every core. Defaults to `getOption("obor.threads", 1L)`. Large files
#'   (NCIt, GO) parse several times faster with more threads; WebAssembly
#'   builds always parse sequentially.
#'
#' @returns An [Ontology]. Terms without a `namespace:` get the header's
#'   `default-namespace`.
#' @export
#' @examples
#' f <- system.file("extdata", "mini.obo.gz", package = "obor")
#' ont <- read_obo(f)
#' ont_terms(ont)
#'
#' # only the term table
#' read_obo(f, tables = character())
read_obo <- function(path, tables = "all", include_obsolete = TRUE,
                     strict = TRUE, threads = getOption("obor.threads", 1L)) {
    tables <- .match_tables(tables)
    stopifnot(
        is.character(path), length(path) == 1L, !is.na(path),
        isTRUE(include_obsolete) || isFALSE(include_obsolete),
        isTRUE(strict) || isFALSE(strict),
        is.numeric(threads), length(threads) == 1L, !is.na(threads), threads >= 0
    )
    tmp <- tempfile("obor-")
    on.exit(unlink(tmp), add = TRUE)

    res <- parse_obo(
        .local_file(path, tmp), c("header", "terms", tables), include_obsolete,
        strict, as.integer(threads)
    )
    .warn_skipped(res$errors)
    .as_ontology(res)
}

#' Read an OBO Graphs JSON ontology
#'
#' Parses an [OBO Graphs](https://github.com/geneontology/obographs) JSON
#' file (as published by the OBO Foundry next to each `.obo`) into the same
#' [Ontology] tables as [read_obo()]. Gzip-compressed files are detected from
#' their contents.
#'
#' The JSON is a rendering of the OWL version of an ontology; the reader maps
#' it back to OBO conventions so the result matches [read_obo()] on the same
#' release:
#'
#' * OBO PURLs become CURIEs (`http://purl.obolibrary.org/obo/GO_0008150`
#'   becomes `GO:0008150`); other IRIs are kept as is.
#' * Relations use their OBO short name (`oboInOwl#shorthand`, e.g.
#'   `part_of`) when the file declares one, else the CURIE.
#' * The deprecated placeholder classes that encode `alt_id`s ("terms
#'   merged") are not terms; their ids are `ont_alt_ids()` of the term they
#'   point to.
#' * `is_transitive` and `is_symmetric` in `ont_typedefs()` are `NA`: OBO Graphs does
#'   not record them.
#' * `ont_header()` has `ontology` and `data-version` (from the graph id and
#'   version IRI), `format-version`, `default-namespace`, `remark`, and one
#'   entry per other ontology annotation, named by its short name (e.g.
#'   `title`, `license`, `has_ontology_root_term`).
#'
#' @inheritParams read_obo
#' @param path Path or URL of a `.json` or `.json.gz` file. URLs are
#'   downloaded to a temporary file first. Only the first graph of a
#'   multi-graph document is read, with a warning.
#'
#' @returns An [Ontology]. Terms without a namespace get the header's
#'   `default-namespace`.
#' @export
#' @examples
#' ont <- read_obograph(system.file("extdata", "mini.json", package = "obor"))
#' ont_terms(ont)
#' ont_edges(ont)
read_obograph <- function(path, tables = "all", include_obsolete = TRUE) {
    tables <- .match_tables(tables)
    stopifnot(
        is.character(path), length(path) == 1L, !is.na(path),
        isTRUE(include_obsolete) || isFALSE(include_obsolete)
    )
    tmp <- tempfile("obor-")
    on.exit(unlink(tmp), add = TRUE)

    res <- parse_obograph(
        .local_file(path, tmp), c("header", "terms", tables), include_obsolete
    )
    n <- attr(res, "n_graphs")
    if (n > 1L) {
        warning(sprintf("%s has %d graphs; reading only the first", path, n),
            call. = FALSE
        )
    }
    .as_ontology(res)
}

.match_tables <- function(tables) {
    choices <- c(
        "edges", "synonyms", "xrefs", "alt_ids", "subsets",
        "replacements", "typedefs"
    )
    if (identical(tables, "all")) {
        return(choices)
    }
    if (length(tables)) {
        tables <- match.arg(tables, choices, several.ok = TRUE)
    }
    tables
}

# Parser output (a list of column lists) -> Ontology.
.as_ontology <- function(res) {
    df <- lapply(res, list2DF)
    header <- split(df$header$value, factor(df$header$tag, unique(df$header$tag)))
    terms <- df$terms
    ns <- header[["default-namespace"]]
    if (length(ns)) {
        terms$namespace[is.na(terms$namespace)] <- ns[[1L]]
    }

    Ontology(
        header = header,
        terms = terms,
        edges = df$edges,
        synonyms = df$synonyms,
        xrefs = df$xrefs,
        alt_ids = df$alt_ids,
        subsets = df$subsets,
        replacements = df$replacements,
        typedefs = df$typedefs
    )
}

.warn_skipped <- function(errors) {
    n <- length(errors$line)
    if (!n) {
        return(invisible())
    }
    first <- utils::head(sprintf("line %d:%d", errors$line, errors$column), 3L)
    warning(sprintf(
        "skipped %d malformed frame%s (%s%s); use strict = TRUE to stop at the first",
        n, if (n > 1L) "s" else "", paste(first, collapse = ", "),
        if (n > 3L) ", ..." else ""
    ), call. = FALSE)
}

#' Check an OBO file's syntax
#'
#' Parses `path` without building any tables and reports every frame that
#' fails to parse. Use it to vet a file before [read_obo()], or to find the
#' lines to fix.
#'
#' @inheritParams read_obo
#' @returns A data frame with one row per malformed frame: `line` and
#'   `column` of the first error in the frame, and the parser's `message`.
#'   Zero rows means the file is syntactically valid.
#' @export
#' @examples
#' validate_obo(system.file("extdata", "mini.obo", package = "obor"))
validate_obo <- function(path, threads = getOption("obor.threads", 1L)) {
    stopifnot(is.character(path), length(path) == 1L, !is.na(path))
    tmp <- tempfile("obor-")
    on.exit(unlink(tmp), add = TRUE)
    res <- parse_obo(.local_file(path, tmp), character(), TRUE, FALSE, as.integer(threads))
    list2DF(res$errors)
}

# A local, existing file for `path`; URLs are downloaded to `tmp`.
.local_file <- function(path, tmp) {
    if (grepl("^(https?|ftp)://", path)) {
        utils::download.file(path, tmp, mode = "wb", quiet = TRUE)
        return(tmp)
    }
    path <- path.expand(path)
    if (!file.exists(path)) {
        stop("file not found: ", path, call. = FALSE)
    }
    path
}
