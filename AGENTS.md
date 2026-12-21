# Agent notes for obor

- Default branch is `devel` (Bioconductor convention). Branch from it; PR into it.
- Squash-merge PRs and delete the branch. Keep the `Co-Authored-By` trailer on agent commits.
- After changing any `#[savvy]` signature or roxygen comment: `just document`, commit the generated
  `R/000-wrappers.R`, `src/init.c`, `src/rust/api.h`, `NAMESPACE` and `man/`.
- Local gate before pushing: `just lint test`. CI runs r-universe's own build workflow
  (`.github/workflows/ci.yml`), including BiocCheck and a WebAssembly build.
- Design: IDEA.md. Work is tracked in GitHub issues (label `tracking` for milestones).
