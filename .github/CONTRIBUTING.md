# Contributing to obor

Thanks for helping. A few conventions keep CI green:

- **Branch from `devel`** and open a pull request against `devel`.
- **Install the hooks once:** `just hooks`. Pre-commit runs `cargo fmt`,
  checks that the savvy wrappers and roxygen docs are regenerated, and lints
  changed R files. Pre-push runs `cargo clippy` and the test suite.
- **Changing Rust signatures?** Run `just document` (savvy-cli update +
  roxygen) and commit the generated files.
- **Tests:** add a `testthat` test with each change; small fixtures live in
  `tests/testthat/fixtures/`.
- **One topic per PR.** PRs are squash-merged.

Bug reports are most useful with a minimal OBO snippet that reproduces the
problem and the output of `sessionInfo()`.

Please note that this project follows a [Code of Conduct](CODE_OF_CONDUCT.md).
