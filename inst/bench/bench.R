# Benchmark obor::read_obo() against ontologyIndex and simona, alone and with
# obor's result converted to each of their classes.
#
#   OBOR_BENCH_DIR=/path/to/cache Rscript inst/bench/bench.R
#
# Ontologies are downloaded to OBOR_BENCH_DIR (default
# tools::R_user_dir("obor", "cache")) unless already there. Every run is a
# fresh Rscript process under GNU time (`/usr/bin/time -v`, Linux):
# wall time is the elapsed time of the parse call alone (system.time()
# inside the child, so R startup and package loading are excluded); memory
# is the child's peak resident set size, which includes R itself and the
# loaded packages. Prints a markdown table to stdout.

dir <- Sys.getenv("OBOR_BENCH_DIR", tools::R_user_dir("obor", "cache"))
dir.create(dir, recursive = TRUE, showWarnings = FALSE)

files <- c(
    "go-basic.obo" = 3L, "mondo.obo" = 3L, "cl.obo" = 3L, "ncit.obo" = 1L
)
for (f in names(files)) {
    dest <- file.path(dir, f)
    if (!file.exists(dest)) {
        message("downloading ", f)
        options(timeout = max(3600, getOption("timeout")))
        utils::download.file(
            paste0("http://purl.obolibrary.org/obo/", f), dest,
            mode = "wb", quiet = TRUE
        )
    }
}

# %s is the file path. cl.obo has malformed frames, so obor runs non-strict.
tools <- c(
    "obor (1 thread)" = "obor::read_obo(%s, threads = 1L, strict = FALSE)",
    "obor (8 threads)" = "obor::read_obo(%s, threads = 8L, strict = FALSE)",
    "obor (1 thread) + as_ontology_index()" =
        "obor::as_ontology_index(obor::read_obo(%s, threads = 1L, strict = FALSE))",
    "obor (1 thread) + as_simona()" =
        paste0(
            "obor::as_simona(obor::read_obo(%s, threads = 1L, strict = FALSE),",
            "remove_cyclic_paths = TRUE)" # Mondo has a cycle
        ),
    "ontologyIndex" = "ontologyIndex::get_ontology(%s, extract_tags = 'everything')",
    "simona" = "simona::import_obo(%s)"
)

time_bin <- "/usr/bin/time"
stopifnot("GNU time (/usr/bin/time) is required" = file.exists(time_bin))

# One parse in a fresh R process: list(sec, rss_mb) or list(error = message).
run_once <- function(call, path) {
    # Load every package the call uses first, so the timing excludes that.
    pkgs <- c(obor = "obor::", ontologyIndex = "ontology_?index", simona = "simona")
    pkgs <- names(pkgs)[vapply(pkgs, grepl, NA, x = call, ignore.case = TRUE)]
    expr <- sprintf(paste0(
        "invisible(suppressWarnings(suppressMessages(lapply(%s, loadNamespace))));",
        "invisible(tryCatch(",
        "cat('OK', system.time(suppressWarnings(suppressMessages(%s)))[['elapsed']]),",
        "error = function(e) cat('ERR', conditionMessage(e))))"
    ), paste(deparse(pkgs), collapse = ""), sprintf(call, deparse(path)))
    rss_file <- tempfile("obor-bench-")
    on.exit(unlink(rss_file))
    out <- suppressWarnings(system2(
        time_bin, c("-v", "-o", shQuote(rss_file), "Rscript", "-e", shQuote(expr)),
        stdout = TRUE, stderr = FALSE
    ))
    out <- paste(out, collapse = " ")
    if (!startsWith(out, "OK ")) {
        msg <- if (startsWith(out, "ERR ")) substring(out, 5L) else "R process died"
        return(list(error = msg))
    }
    rss <- grep("Maximum resident set size", readLines(rss_file), value = TRUE)
    list(
        sec = as.numeric(substring(out, 4L)),
        rss_mb = as.numeric(sub(".*: *", "", rss)) / 1024
    )
}

rows <- list()
for (f in names(files)) {
    path <- file.path(dir, f)
    for (tool in names(tools)) {
        message(f, ": ", tool)
        runs <- lapply(seq_len(files[[f]]), function(i) run_once(tools[[tool]], path))
        err <- Find(function(r) !is.null(r$error), runs)
        rows[[length(rows) + 1L]] <- if (is.null(err)) {
            c(
                f, tool, sprintf("%.2f", stats::median(vapply(runs, `[[`, 0, "sec"))),
                sprintf("%.0f", max(vapply(runs, `[[`, 0, "rss_mb")))
            )
        } else {
            c(f, tool, paste("error:", gsub("[|\n]", " ", err$error)), "")
        }
    }
}

sizes <- sprintf("%.0f MB", file.size(file.path(dir, names(files))) / 1e6)
cat(
    sprintf(
        "Date: %s. %s; obor %s, ontologyIndex %s, simona %s; %d cores.\n\n",
        Sys.Date(), R.version.string, utils::packageVersion("obor"),
        utils::packageVersion("ontologyIndex"), utils::packageVersion("simona"),
        parallel::detectCores()
    ),
    "| File | Parser | Time (s) | Peak RSS (MB) |\n",
    "|---|---|---:|---:|\n",
    sep = ""
)
for (r in rows) {
    r[[1L]] <- sprintf("%s (%s)", r[[1L]], sizes[match(r[[1L]], names(files))])
    cat("| ", paste(r, collapse = " | "), " |\n", sep = "")
}
