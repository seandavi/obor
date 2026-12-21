# obor

<!-- badges: start -->
[![CI](https://github.com/seandavi/obor/actions/workflows/ci.yml/badge.svg?branch=devel)](https://github.com/seandavi/obor/actions/workflows/ci.yml)
<!-- badges: end -->

Fast, spec-compliant parsing of biomedical ontologies in **OBO 1.4** and
**OBO Graphs JSON** for R. Parsing and gzip decompression happen in Rust
([fastobo](https://github.com/fastobo/fastobo)); R gets normalized,
analysis-ready tables (terms, edges, synonyms, xrefs, ...) in one S7
`Ontology` object.

> **Status:** early development. See the
> [v0.1.0 tracking issue](https://github.com/seandavi/obor/issues?q=is%3Aissue+label%3Atracking)
> for what works today.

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
ont@terms     # id, name, namespace, definition, comment, is_obsolete
ont@edges     # from, to, relation (is_a, part_of, ...)
ont@xrefs     # e.g. Mondo -> NCIt / ICD-O mappings for cancer terms

# Mondo disease terms with their ICD-O morphology codes
icdo <- ont@xrefs[startsWith(ont@xrefs$xref, "ICDO:"), c("id", "xref")]
head(merge(icdo, ont@terms[, c("id", "name")]), 2)
#>              id        xref                         name
#> 1 MONDO:0000377 ICDO:8650/3  malignant Leydig cell tumor
#> 2 MONDO:0000378 ICDO:8630/3 malignant Sertoli cell tumor

# OBO Graphs JSON gives the same tables
go <- read_obograph("http://purl.obolibrary.org/obo/go/go-basic.json")
```

The [cancer vignette](vignettes/cancer.qmd) walks the NCIt neoplasm hierarchy
and OncoTree slim, maps Mondo cancer terms to NCIt and ICD-O, and lists HPO
tumor phenotypes with their synonyms.

## Development

```sh
just hooks   # install the git pre-commit / pre-push hooks
just check   # R CMD check
just --list  # everything else
```

The default branch is `devel`, as in Bioconductor. See
[CONTRIBUTING.md](.github/CONTRIBUTING.md).

## Funding

Funded by NCI U24CA289073 (ITCR Bioconductor).

## License

MIT. Bundled Rust crates keep their own licenses.
