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
#'   `@replacements` meaningful.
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
#' ont@terms
#'
#' # only the term table
#' read_obo(f, tables = character())
read_obo <- function(path, tables = "all", include_obsolete = TRUE,
                     strict = TRUE, threads = getOption("obor.threads", 1L)) {
    choices <- c(
        "edges", "synonyms", "xrefs", "alt_ids", "subsets",
        "replacements", "typedefs"
    )
    if (identical(tables, "all")) {
        tables <- choices
    } else if (length(tables)) {
        tables <- match.arg(tables, choices, several.ok = TRUE)
    }
    stopifnot(
        is.character(path), length(path) == 1L, !is.na(path),
        isTRUE(include_obsolete) || isFALSE(include_obsolete),
        isTRUE(strict) || isFALSE(strict),
        is.numeric(threads), length(threads) == 1L, !is.na(threads), threads >= 0
    )

    if (.is_url(path)) {
        tmp <- tempfile("obor-")
        on.exit(unlink(tmp), add = TRUE)
        path <- .download(path, tmp)
    }
    path <- .check_file(path)

    res <- parse_obo(
        path, c("header", "terms", tables), include_obsolete, strict,
        as.integer(threads)
    )
    .warn_skipped(res$errors)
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
    if (.is_url(path)) {
        tmp <- tempfile("obor-")
        on.exit(unlink(tmp), add = TRUE)
        path <- .download(path, tmp)
    }
    res <- parse_obo(.check_file(path), character(), TRUE, FALSE, as.integer(threads))
    list2DF(res$errors)
}

.is_url <- function(path) grepl("^(https?|ftp)://", path)

.download <- function(url, dest) {
    utils::download.file(url, dest, mode = "wb", quiet = TRUE)
    dest
}

.check_file <- function(path) {
    path <- path.expand(path)
    if (!file.exists(path)) {
        stop("file not found: ", path, call. = FALSE)
    }
    path
}
