# Agent notes for obor

- Default branch is `devel` (Bioconductor convention). Branch from it; PR into it.
- Squash-merge PRs and delete the branch. Keep the `Co-Authored-By` trailer on agent commits.
- After changing any `#[savvy]` signature or roxygen comment: `just document`, commit the generated
  `R/000-wrappers.R`, `src/init.c`, `src/rust/api.h`, `NAMESPACE` and `man/`.
- `just install`/`just test` use a per-worktree library (`./.lib`); use `R_LIBS=.lib` (or `just r`)
  to run against this worktree's build. Don't `R CMD INSTALL` into the shared user library.
- Local gate before pushing: `just lint test`. CI runs r-universe's own build workflow
  (`.github/workflows/ci.yml`), including BiocCheck and a WebAssembly build.
- Crates are vendored in `src/rust/vendor.tar.xz` (committed, ~2.5 MB) so CRAN/Bioconductor
  build offline; Makevars uses it when present. After any `Cargo.lock` change run `just vendor`
  (also regenerates `inst/AUTHORS`) and commit both. MSRV is `rust-version` in Cargo.toml; keep
  it in sync with DESCRIPTION's `SystemRequirements` and CI's `msrv` job.
- Never use `@` on an `Ontology` outside `R/class-ontology.R`, including in docs, examples and
  tests: use the accessors (`edges(x)`, ...). A new property needs a documented accessor.
- Design: IDEA.md. Work is tracked in GitHub issues (label `tracking` for milestones).
