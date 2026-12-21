```markdown
# `obor`: High-Performance OBO & OBO Graphs Parser for R

## 1. Overview & Motivation

`obor` is a Rust-backed R package for fast, spec-compliant parsing and validation of biomedical ontologies in **OBO 1.4** and **OBO Graphs JSON** formats.

Existing R/Bioconductor ontology tools either parse OBO flat files in pure R (`ontologyIndex`, `simona`), shell out to Java (`robot.jar`), or spin up Python (`owlready2` via `basilisk`). `obor` fills the native I/O gap by doing all decompression, parallel parsing, and columnar projection in Rust, crossing the R FFI boundary once to return normalized, analysis-ready tables wrapped in an **S7** class.

---

## 2. Scope

### In Scope (v0.1 – v0.2)
* **OBO 1.4 parsing:** Full spec-compliant parsing via the Rust `fastobo` crate.
* **OBO Graphs JSON parsing:** Support for OBO Foundry's modern JSON format, deserialized with `serde_json` into our own structs (not `fastobo-graphs`, whose model drops `propertyType` and `synonymType`).
* **Transparent compression:** Native streaming decompression of `.obo.gz` and `.json.gz` via `flate2` (no temp files).
* **Selective columnar projection:** Parse and project only requested tables (`terms`, `edges`, `synonyms`, `xrefs`, `alt_ids`, `subsets`, `header`) directly into pre-sized R atomic vectors.
* **Syntax validation:** Fast `validate_obo()` returning exact line/column diagnostics without allocating R data frames.
* **S7 1.0+ object model:** Strictly typed `Ontology` class with bidirectional S4 interoperability (`S7::S4_register()`).
* **Ecosystem converters:** Zero-rewrite adapters (`S7::convert()` / `as_*()`) to `simona::ontology_DAG`, `ontologyIndex::ontology_index`, and `S4Vectors::DataFrame` (all in `Suggests`).

### Out of Scope (Non-Goals for v1)
* **Semantic similarity & DAG algorithms:** Handled in C++ by `simona`.
* **SPARQL / RDF triple stores:** Handled in Rust on CRAN by `roxigraph`.
* **REST API clients (OLS, BioPortal):** Handled by `rols`.
* **Full OWL2 DL parsing:** Deferred to Phase 2 or a separate companion package (`hornedowlr` wrapping `horned-owl`) to keep `obor` MIT-licensed, lightweight, and fast to compile.

---

## 3. Architecture

All heavy work—decompression, lexing, AST construction, filtering, and columnar flattening—happens in Rust. R receives pre-sized vectors in a single FFI crossing.


```

.obo / .obo.gz / .json / .json.gz
│
▼
┌─────────────────────────────────────────┐
│ Rust Core (src/rust/)                   │
│  • flate2 (streaming gzip)              │
│  • fastobo (parallel) / serde_json      │
│  • Columnar projector -> Vec buffers │
└──────────────┬──────────────────────────┘
│  Single FFI crossing (savvy)
▼
┌─────────────────────────────────────────┐
│ R Layer (R/)                            │
│  • S7 Ontology class + validators       │
│  • Computed properties (n_terms, etc.)  │
│  • S7::convert() adapters (Suggests)    │
└─────────────────────────────────────────┘

```

### Key Technical Choices
* **R–Rust Bridge (`savvy`):** Chosen over `extendr` for its minimal footprint, low GC-protection overhead, and explicit separation of read-only inputs vs. owned outputs—ideal for an output-heavy parser with a small API surface.
* **Class System (`S7 >= 1.0.0`):** Provides formal property type-checking, validators, computed/read-only properties, `convert()` coercion, and bidirectional S4 compatibility without S4's boilerplate or Bioconductor-only coupling.
* **Threading & WebR/WASM:**
  * Native targets enable `fastobo`'s `threading` feature.
  * Default `threads = 1L` in `R CMD check` / CI environments; opt-in multithreading (`threads = 0L` for all cores, or `getOption("obor.threads")`) interactively.
  * Feature-gate `threading` behind `#[cfg(not(target_arch = "wasm32"))]` in `Cargo.toml` so R-universe can build WebR/WASM binaries automatically.

---

## 4. Data Model (S7)

Rather than returning deeply nested ragged lists, `obor` stores normalized relational tables inside an S7 `Ontology` object:

| Property | Type | Columns / Structure |
| :--- | :--- | :--- |
| `@header` | `list` | `format_version`, `data_version`, `ontology`, `default_namespace`, `remark`, etc. |
| `@terms` | `data.frame` | `id`, `name`, `namespace`, `definition`, `is_obsolete`, `replaced_by`, `comment` |
| `@edges` | `data.frame` | `from`, `to`, `relation` (`is_a`, `part_of`, `regulates`, etc.) |
| `@synonyms` | `data.frame` | `id`, `synonym`, `scope` (`EXACT`, `BROAD`, `NARROW`, `RELATED`), `type` |
| `@xrefs` | `data.frame` | `id`, `xref`, `description` |
| `@alt_ids` | `data.frame` | `id`, `alt_id` |
| `@subsets` | `data.frame` | `id`, `subset` |
| `@n_terms` | *computed* | `nrow(self@terms)` (read-only, zero extra memory) |
| `@n_edges` | *computed* | `nrow(self@edges)` (read-only, zero extra memory) |

### S7 Class Sketch
```r
Ontology := S7::new_class(
  properties = list(
    header   = S7::class_list,
    terms    = S7::class_data.frame,
    edges    = S7::class_data.frame,
    synonyms = S7::class_data.frame,
    xrefs    = S7::class_data.frame,
    alt_ids  = S7::class_data.frame,
    subsets  = S7::class_data.frame,
    n_terms  = S7::new_property(getter = function(self) nrow(self@terms)),
    n_edges  = S7::new_property(getter = function(self) nrow(self@edges))
  ),
  validator = function(self) {
    if (!"id" %in% names(self@terms)) {
      "@terms must contain an 'id' column"
    }
  }
)

```

---

## 5. Public R API

```r
# Core readers (auto-detects .gz; supports local paths or URLs)
ont <- read_obo(path, tables = "all", include_obsolete = FALSE, threads = 1L)
ont <- read_obograph(path, tables = "all", include_obsolete = FALSE)

# Fast syntax validation (no R table allocation)
validate_obo(path)

# Ecosystem adapters (packages live in Suggests)
dag <- as_simona(ont)             # -> simona::ontology_DAG
oi  <- as_ontology_index(ont)     # -> ontologyIndex::ontology_index
dfs <- as_bioc_dataframes(ont)    # -> list of S4Vectors::DataFrame

```

---

## 6. Repository Layout

Structured at the repository root to remain directly compatible with **Bioconductor**, **CRAN**, and **R-universe**:

```text
obor/
├── DESCRIPTION           # Imports: S7; Suggests: simona, ontologyIndex, S4Vectors, testthat
├── NAMESPACE
├── LICENSE               # MIT
├── configure             # Locate cargo/rustc; handle offline vendoring
├── configure.win         # Windows GNU target check
├── R/
│   ├── class-ontology.R  # S7 Ontology class, print/summary, S4_register()
│   ├── read.R            # read_obo(), read_obograph(), validate_obo()
│   ├── convert.R         # S7::convert() and as_*() adapters
│   ├── zzz.R             # .onLoad() -> S7::methods_register()
│   └── 000-wrappers.R    # Auto-generated savvy wrappers
├── src/
│   ├── Makevars.in       # Caps cargo parallelism (-j 2) for CRAN/Bioc
│   ├── Makevars.win.in
│   ├── init.c            # Auto-generated savvy C registration
│   └── rust/
│       ├── Cargo.toml
│       ├── Cargo.lock
│       └── src/
│           ├── lib.rs        # savvy FFI entrypoints
│           ├── obo.rs        # fastobo streaming + columnar projection
│           ├── obograph.rs   # OBO Graphs JSON (serde_json) projection
│           └── validate.rs   # fastobo syntax validator
└── tests/
    └── testthat/
        ├── fixtures/         # Small .obo, .obo.gz, .json, and malformed test files
        ├── test-read-obo.R
        ├── test-obograph.R
        ├── test-s7-class.R
        └── test-convert.R

```

---

## 7. Milestones & Distribution Plan

1. **v0.1.0 (R-universe MVP):**
* `read_obo()`, `validate_obo()`, S7 `Ontology` class, `testthat` suite.
* Automated Windows, macOS, Linux, and WebR/WASM builds via R-universe.
* Benchmark suite against `ontologyIndex` and `simona` on Gene Ontology (`go-basic.obo`), Mondo, and Cell Ontology.


2. **v0.2.0 (Ecosystem Integration):**
* `read_obograph()` via `serde_json` (see §2 for why not `fastobo-graphs`).
* `as_simona()`, `as_ontology_index()`, `as_bioc_dataframes()`, and `S7::S4_register()`.


3. **v0.3.0 (CRAN / Bioconductor Submission):**
* Offline crate vendoring (`src/rust/vendor.tar.xz`), `inst/AUTHORS` license attribution, `-j 2` build caps, and conservative MSRV alignment with CRAN and Bioconductor Build System (BBS).



```

```
