# Rebuild the cancer excerpts in inst/extdata/ used by vignettes/cancer.qmd.
#
# Usage: Rscript inst/scripts/make-cancer-extdata.R <data-dir> [out-dir]
#
# <data-dir> holds ncit.obo, mondo.obo and hp.obo downloaded from
# http://purl.obolibrary.org/obo/{ncit,mondo,hp}.obo. Term ids are selected
# with obor; the matching [Term] and [Typedef] stanzas are then copied from
# the source text (after the source header), so each excerpt is valid OBO in
# the source's own wording. `property_value:` and `intersection_of:` lines are
# dropped: obor does not read them and they are about half of
# NCIt's bytes.
library(obor)

args <- commandArgs(trailingOnly = TRUE)
data_dir <- args[1L]
out_dir <- if (length(args) > 1L) args[2L] else file.path("inst", "extdata")

# Terms reachable from `start` over is_a edges, `depth` steps at most.
# `down = TRUE` walks to children, `FALSE` to parents.
is_a_closure <- function(ont, start, depth = Inf, down = TRUE) {
    e <- ont_edges(ont)[ont_edges(ont)$relation == "is_a", ]
    nbr <- if (down) split(e$from, e$to) else split(e$to, e$from)
    seen <- front <- start
    while (length(front) && depth > 0) {
        front <- setdiff(unlist(nbr[front], use.names = FALSE), seen)
        seen <- c(seen, front)
        depth <- depth - 1
    }
    seen
}

write_excerpt <- function(src, ont, ids, dest) {
    lines <- readLines(src, encoding = "UTF-8")
    starts <- grep("^\\[", lines)
    stopifnot(startsWith(lines[starts + 1L], "id: "))
    ends <- c(starts[-1L] - 1L, length(lines))
    stanza_id <- substring(lines[starts + 1L], 5L)
    kind <- lines[starts]

    rels <- unique(ont_edges(ont)$relation[ont_edges(ont)$from %in% ids])
    keep <- (kind == "[Term]" & stanza_id %in% ids) |
        (kind == "[Typedef]" & stanza_id %in% rels)
    rows <- unlist(Map(seq.int, starts[keep], ends[keep]), use.names = FALSE)

    header <- lines[seq_len(starts[1L] - 1L)]
    body <- lines[rows]
    out <- c(
        header[nzchar(header)],
        "remark: Excerpt made by obor's inst/scripts/make-cancer-extdata.R.",
        "",
        body[!grepl("^(property_value|intersection_of): ", body)]
    )
    con <- gzfile(dest, "w", compression = 9L)
    writeLines(out, con, useBytes = TRUE)
    close(con)
    message(sprintf(
        "%s: %d terms, %d typedefs, %.0f KB", basename(dest),
        sum(keep & kind == "[Term]"), sum(keep & kind == "[Typedef]"),
        file.size(dest) / 1024
    ))
}

# NCIt: every OncoTree slim term and all of its is_a ancestors, so the slim
# hangs off its real tree below Neoplasm (NCIT:C3262).
ncit_file <- file.path(data_dir, "ncit.obo")
ncit <- read_obo(ncit_file, tables = c("edges", "subsets"), threads = 8L)
oncotree <- ont_subsets(ncit)$id[ont_subsets(ncit)$subset == "oncotree_slim"]
ncit_ids <- is_a_closure(ncit, oncotree, down = FALSE)
ncit_out <- file.path(out_dir, "ncit-neoplasm-excerpt.obo.gz")
write_excerpt(ncit_file, ncit, ncit_ids, ncit_out)

# Mondo: cancer (MONDO:0004992) two levels down.
mondo_file <- file.path(data_dir, "mondo.obo")
mondo <- read_obo(mondo_file, tables = "edges", threads = 8L)
mondo_ids <- is_a_closure(mondo, "MONDO:0004992", depth = 2)
mondo_out <- file.path(out_dir, "mondo-cancer-excerpt.obo.gz")
write_excerpt(mondo_file, mondo, mondo_ids, mondo_out)

# HPO: the whole Neoplasm (HP:0002664) subtree.
hp_file <- file.path(data_dir, "hp.obo")
hp <- read_obo(hp_file, tables = "edges", threads = 8L)
hp_ids <- is_a_closure(hp, "HP:0002664")
hp_out <- file.path(out_dir, "hp-neoplasm-excerpt.obo.gz")
write_excerpt(hp_file, hp, hp_ids, hp_out)
