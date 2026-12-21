//! savvy FFI entry points for obor. Parsing lives in sibling modules.

use savvy::savvy;

/// Version of the compiled Rust crate, for bug reports.
/// @noRd
#[savvy]
fn rust_info() -> savvy::Result<savvy::Sexp> {
    let out = savvy::OwnedStringSexp::try_from_scalar(env!("CARGO_PKG_VERSION"))?;
    Ok(out.into())
}
