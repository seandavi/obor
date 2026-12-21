# obor task runner. `just --list` for recipes.

# ponytail: borrow Quarto's bundled pandoc for vignettes/README checks when pandoc isn't installed
export RSTUDIO_PANDOC := env('RSTUDIO_PANDOC', `q=$(command -v quarto) && echo $(dirname $(readlink -f $q))/tools/x86_64 || true`)

# Regenerate savvy wrappers and roxygen docs/NAMESPACE
document:
    savvy-cli update .
    Rscript -e 'roxygen2::roxygenise()'

# Per-worktree library, so parallel worktrees don't overwrite each other's install
lib := justfile_directory() / ".lib"

# Install the package (release build) into ./.lib
install:
    mkdir -p {{lib}}
    R CMD INSTALL --no-multiarch -l {{lib}} .

# Run the testthat suite against the ./.lib install
test: install
    R_LIBS={{lib}} Rscript -e 'testthat::test_dir("tests/testthat", package = "obor", load_package = "installed", stop_on_failure = TRUE)'

# R session using this worktree's install
r: install
    R_LIBS={{lib}} R

# Rust unit tests (no R session)
test-rust:
    cargo test --manifest-path src/rust/Cargo.toml

# Formatting and lints (what CI's lint job runs); lintr resolves internals from the ./.lib install
lint: install
    cargo fmt --manifest-path src/rust/Cargo.toml --check
    cargo clippy --manifest-path src/rust/Cargo.toml --all-targets -- -D warnings
    R_LIBS={{lib}} Rscript -e 'l <- lintr::lint_package(); print(l); quit(status = length(l) > 0)'

# Auto-format Rust and R code
fmt:
    cargo fmt --manifest-path src/rust/Cargo.toml
    Rscript -e 'styler::style_pkg(indent_by = 4L, exclude_files = "R/000-wrappers.R")'

# R CMD check as CRAN would, then BiocCheck
check:
    rm -rf check && mkdir check
    cd check && R CMD build .. && _R_CHECK_FORCE_SUGGESTS_=false R CMD check --as-cran --no-manual obor_*.tar.gz
    Rscript -e 'BiocCheck::BiocCheck(list.files("check", "tar.gz$", full.names = TRUE), "new-package" = TRUE)'

# Pack every crate in Cargo.lock into src/rust/vendor.tar.xz for offline builds (rerun after
# changing Cargo.lock, and commit it with inst/AUTHORS). Reproducible: sorted, fixed mtime/owner.
vendor: authors
    cd src/rust && rm -rf vendor && cargo vendor -q --locked vendor > /dev/null
    cd src/rust && tar --sort=name --mtime='1970-01-01 00:00:00Z' --owner=0 --group=0 --numeric-owner --mode='u+rwX,go+rX,go-w' -cf - vendor | xz -9 -T1 > vendor.tar.xz
    rm -rf src/rust/vendor
    ls -l src/rust/vendor.tar.xz

# List the bundled crates' versions, authors and licenses in inst/AUTHORS
authors:
    cargo metadata --format-version 1 --locked --manifest-path src/rust/Cargo.toml | python3 tools/authors.py > inst/AUTHORS

# Build the pkgdown site into docs/ (CI deploys it from devel)
site: install
    R_LIBS={{lib}} Rscript -e 'pkgdown::build_site(new_process = FALSE, install = FALSE, preview = FALSE)'

# Point git at the repo's hooks
hooks:
    git config core.hooksPath .githooks
