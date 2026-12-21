# obor

<!-- badges: start -->
[![CI](https://github.com/seandavi/obor/actions/workflows/ci.yml/badge.svg?branch=devel)](https://github.com/seandavi/obor/actions/workflows/ci.yml)
<!-- badges: end -->

Fast, spec-compliant parsing of biomedical ontologies in **OBO 1.4** and
**OBO Graphs JSON** for R. Parsing and gzip decompression happen in Rust
([fastobo](https://github.com/fastobo/fastobo)); R gets normalized,
analysis-ready tables (terms, edges, synonyms, xrefs, ...) in one S7
`Ontology` object.

Documentation: <https://seandavi.github.io/obor/>

> **Status:** feature-complete for a first release and being prepared for
> submission to Bioconductor. See the
> [tracking issues](https://github.com/seandavi/obor/issues?q=is%3Aissue+label%3Atracking).

## Installation

```r
# Needs a Rust toolchain (https://rustup.rs) when building from source.
remotes::install_github("seandavi/obor@devel")
```

## Usage

```r
library(obor)
ont <- read_obo("http://purl.obolibrary.org/obo/mondo.obo")
ont
terms(ont)     # id, name, namespace, definition, comment, is_obsolete
edges(ont)     # from, to, relation (is_a, part_of, ...)
xrefs(ont)     # e.g. Mondo -> NCIt / ICD-O mappings for cancer terms

# Mondo disease terms with their ICD-O morphology codes
icdo <- xrefs(ont)[startsWith(xrefs(ont)$xref, "ICDO:"), c("id", "xref")]
head(merge(icdo, terms(ont)[, c("id", "name")]), 2)
#>              id        xref                         name
#> 1 MONDO:0000377 ICDO:8650/3  malignant Leydig cell tumor
#> 2 MONDO:0000378 ICDO:8630/3 malignant Sertoli cell tumor

# OBO Graphs JSON gives the same tables
go <- read_obograph("http://purl.obolibrary.org/obo/go/go-basic.json")

# Hand off to other ontology packages
dag <- as_simona(ont)          # simona::ontology_DAG (is_a edges)
oi <- as_ontology_index(ont)   # ontologyIndex::ontology_index
dfs <- as_bioc_dataframes(ont) # list of S4Vectors::DataFrame
```

The [cancer vignette](https://seandavi.github.io/obor/articles/cancer.html) walks the NCIt neoplasm hierarchy
and OncoTree slim, maps Mondo cancer terms to NCIt and ICD-O, and lists HPO
tumor phenotypes with their synonyms.

## Performance

Parse time and peak memory on go-basic, Mondo, Cell Ontology and NCIt
(2026-12-21; R 4.6.2, obor 0.99.0, ontologyIndex 2.12, simona 1.12.0; Linux, 64 cores):

| File | Parser | Time (s) | Peak RSS (MB) |
|---|---|---:|---:|
| go-basic.obo (32 MB) | obor (1 thread) | 2.23 | 242 |
| go-basic.obo (32 MB) | obor (8 threads) | 1.11 | 259 |
| go-basic.obo (32 MB) | ontologyIndex | 8.94 | 586 |
| go-basic.obo (32 MB) | simona | 25.89 | 599 |
| mondo.obo (53 MB) | obor (1 thread) | 4.22 | 249 |
| mondo.obo (53 MB) | obor (8 threads) | 1.74 | 265 |
| mondo.obo (53 MB) | ontologyIndex | error: Cycle detected in ontology! See ancestors of CL:0001031 |  |
| mondo.obo (53 MB) | simona | 27.96 | 662 |
| cl.obo (20 MB) | obor (1 thread) | 1.16 | 143 |
| cl.obo (20 MB) | obor (8 threads) | 0.43 | 153 |
| cl.obo (20 MB) | ontologyIndex | 8.20 | 995 |
| cl.obo (20 MB) | simona | 5.97 | 414 |
| ncit.obo (248 MB) | obor (1 thread) | 15.95 | 639 |
| ncit.obo (248 MB) | obor (8 threads) | 6.52 | 636 |
| ncit.obo (248 MB) | ontologyIndex | 95.90 | 6485 |
| ncit.obo (248 MB) | simona | 66.37 | 1439 |

Method: [`inst/bench/bench.R`](inst/bench/bench.R) runs each parse in a fresh `Rscript`
under `/usr/bin/time -v`; time is the elapsed time of the parse call (median of 3 runs, 1 for
NCIt), memory is the process's peak RSS including R itself. obor runs with `strict = FALSE`
(cl.obo has malformed frames), ontologyIndex with `extract_tags = "everything"`, simona with
its defaults (`is_a` only).

## Development

```sh
just hooks   # install the git pre-commit / pre-push hooks
just check   # R CMD check
just --list  # everything else
```

The default branch is `devel`, as in Bioconductor. See
[CONTRIBUTING.md](.github/CONTRIBUTING.md).

## The name

**OBO** + **R**. It also turns out to be a word in quite a few languages:

| Language | *obor* means |
|---|---|
| Czech | a field of study |
| Indonesian, Malay | a torch; in Indonesian, figuratively, a source of enlightenment |
| Slovak | a giant |
| Romanian | a cattle pen or a market, and a neighborhood of Bucharest |
| Serbo-Croatian | a cattle pen |
| Bulgarian, Macedonian (*обор*) | a barn or stable |

We were aiming for the first two. Definitions are from
[Wiktionary](https://en.wiktionary.org/wiki/obor).

## Funding

Funded by NCI U24CA289073 (ITCR Bioconductor).

## License

MIT. Bundled Rust crates keep their own licenses.
