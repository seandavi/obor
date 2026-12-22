# obor 0.99.1

* **Breaking:** the accessors are named `ont_*`: `ont_terms()`, `ont_edges()`,
  `ont_synonyms()`, `ont_xrefs()`, `ont_alt_ids()`, `ont_subsets()`,
  `ont_replacements()`, `ont_typedefs()`, `ont_header()`, `ont_n_terms()` and
  `ont_n_edges()`. The old names masked functions in other packages, such as
  `graph::edges()`.
* `ont_typedefs()` has a new column `curie`, a common identifier for relations
  that files name differently (`part_of` in GO, `BFO:0000050` in Cell Ontology).
* `as_simona()` and `as_ontology_index()` accept a relation by id, CURIE or name.
  Before, `relations = "part_of"` silently found nothing in files that use
  `BFO:0000050`. A relation without any edges now gives a warning.

# obor 0.99.0

* `read_obo()` parses OBO 1.4 (plain or gzip) into an S7 `Ontology` with
  terms, edges, synonyms, xrefs, alt_ids, subsets, replacements and typedefs
  tables; `strict = FALSE` skips malformed frames with a warning.
* `read_obo(threads =)` parses in parallel (`0L` = all cores); about 4x faster
  on GO and NCIt with 8 threads. WebAssembly builds parse sequentially.
* Every part of an `Ontology` has a documented accessor: `terms()` (a method
  for `stats::terms()`), `edges()`, `synonyms()`, `xrefs()`, `alt_ids()`,
  `subsets()`, `replacements()`, `typedefs()`, `header()`, `n_terms()` and
  `n_edges()`. Use these instead of `@`; the properties are internal.
* `read_obograph()` reads OBO Graphs JSON (plain or gzip) into the same
  tables as `read_obo()`: OBO PURLs become CURIEs and relations their OBO
  short names (`part_of`). On GO every table matches `read_obo()`'s
  except 3 comments that differ in trailing whitespace, and the 71 MB
  `go-basic.json` reads in about 0.6 s. Typedef `is_transitive` and
  `is_symmetric` are `NA`, as OBO Graphs does not record them.
* Identifiers come back without OBO escapes (`Wikipedia:35:1`, not
  `Wikipedia:35\:1`).
* Adapters to other ontology packages (all in Suggests): `as_simona()` builds
  a simona `ontology_DAG` from the chosen edge relations (obsolete terms
  dropped; simona adds a super root when there are several roots),
  `as_ontology_index()` an ontologyIndex `ontology_index` with names and
  obsolete flags, and `as_bioc_dataframes()` a list of S4Vectors
  `DataFrame`s. `S7::convert()` also converts to `ontology_index` and, once
  simona is loaded, to `simona::ontology_DAG`.
* `Ontology` is registered with S4 (`S7::S4_register()`) as class
  `"obor::Ontology"`, so S4 classes can hold one in a slot.
* `validate_obo()` lists every malformed frame (line, column, message)
  without building tables.
* New vignette `cancer.qmd`: NCIt neoplasm hierarchy and OncoTree slim, Mondo
  cancer terms mapped to NCIt and ICD-O, HPO tumor phenotypes. Runs on small
  NCIt, Mondo and HPO excerpts in `inst/extdata/` (provenance in its README).
* Rust crates are vendored (`src/rust/vendor.tar.xz`) for offline installs;
  requires rustc >= 1.81. Crate authors and licenses are in `inst/AUTHORS`.
* Package skeleton: savvy (Rust) bridge, r-universe CI, git hooks.
* `inst/bench/bench.R` benchmarks `read_obo()` against ontologyIndex and
  simona on GO, Mondo, CL and NCIt; results are in the README.
