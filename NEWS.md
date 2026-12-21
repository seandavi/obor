# obor 0.99.0

* `read_obo()` parses OBO 1.4 (plain or gzip) into an S7 `Ontology` with
  terms, edges, synonyms, xrefs, alt_ids, subsets, replacements and typedefs
  tables; `strict = FALSE` skips malformed frames with a warning.
* `read_obo(threads =)` parses in parallel (`0L` = all cores); about 4x faster
  on GO and NCIt with 8 threads. WebAssembly builds parse sequentially.
* `validate_obo()` lists every malformed frame (line, column, message)
  without building tables.
* Package skeleton: savvy (Rust) bridge, r-universe CI, git hooks.
