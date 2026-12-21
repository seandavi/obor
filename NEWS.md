# obor 0.99.0

* `read_obo()` parses OBO 1.4 (plain or gzip) into an S7 `Ontology` with
  terms, edges, synonyms, xrefs, alt_ids, subsets, replacements and typedefs
  tables; `strict = FALSE` skips malformed frames with a warning.
* Package skeleton: savvy (Rust) bridge, r-universe CI, git hooks.
