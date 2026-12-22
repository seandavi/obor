// Assisted-by: Claude (Anthropic). See "AI use" in README.md.

//! savvy FFI entry points for obor. Parsing lives in sibling modules.

mod obo;
mod obograph;

use savvy::{
    savvy, OwnedIntegerSexp, OwnedListSexp, OwnedLogicalSexp, OwnedStringSexp, StringSexp,
};

/// Version of the compiled Rust crate, for bug reports.
/// @noRd
#[savvy]
fn rust_info() -> savvy::Result<savvy::Sexp> {
    let out = OwnedStringSexp::try_from_scalar(env!("CARGO_PKG_VERSION"))?;
    Ok(out.into())
}

/// Parse an OBO file into a named list of column lists, plus `errors`.
/// @noRd
#[savvy]
fn parse_obo(
    path: &str,
    tables: StringSexp,
    include_obsolete: bool,
    strict: bool,
    threads: i32,
) -> savvy::Result<savvy::Sexp> {
    let tables = tables.to_vec();
    let threads = match usize::try_from(threads) {
        Ok(0) => std::thread::available_parallelism().map_or(1, |n| n.get()),
        Ok(n) => n,
        Err(_) => return Err(savvy::Error::new("threads must be >= 0")),
    };
    let opt = obo::Options {
        tables: &tables,
        include_obsolete,
        strict,
        threads,
    };
    let reader = obo::open(path).map_err(|e| savvy::Error::new(format!("{path}: {e}")))?;
    let parsed = obo::parse(reader, &opt).map_err(savvy::Error::new)?;
    Ok(parsed_to_list(&parsed)?.into())
}

/// Parse an OBO Graphs JSON file into the same list as `parse_obo`, with an
/// `n_graphs` attribute (only the first graph is read).
/// @noRd
#[savvy]
fn parse_obograph(
    path: &str,
    tables: StringSexp,
    include_obsolete: bool,
) -> savvy::Result<savvy::Sexp> {
    let tables = tables.to_vec();
    let reader = obo::open(path).map_err(|e| savvy::Error::new(format!("{path}: {e}")))?;
    let res = obograph::parse(reader, &tables, include_obsolete)
        .map_err(|e| savvy::Error::new(format!("{path}: {e}")))?;
    let mut out = parsed_to_list(&res.parsed)?;
    let n = i32::try_from(res.n_graphs).unwrap_or(i32::MAX);
    out.set_attrib("n_graphs", OwnedIntegerSexp::try_from_scalar(n)?.into())?;
    Ok(out.into())
}

fn parsed_to_list(parsed: &obo::Parsed) -> savvy::Result<OwnedListSexp> {
    let mut out = OwnedListSexp::new(parsed.tables.len() + 1, true)?;
    for (i, (name, table)) in parsed.tables.iter().enumerate() {
        out.set_name_and_value(i, name, table_to_list(table)?)?;
    }
    let errors = obo::errors_table(&parsed.errors);
    out.set_name_and_value(parsed.tables.len(), "errors", table_to_list(&errors)?)?;
    Ok(out)
}

fn table_to_list(t: &obo::Table) -> savvy::Result<OwnedListSexp> {
    let mut l = OwnedListSexp::new(t.cols.len(), true)?;
    for (i, (name, col)) in t.cols.iter().enumerate() {
        match col {
            obo::Col::Str(v) => {
                let mut s = OwnedStringSexp::new(v.len())?;
                for (j, x) in v.iter().enumerate() {
                    match x {
                        Some(x) => s.set_elt(j, x)?,
                        None => s.set_na(j)?,
                    }
                }
                l.set_name_and_value(i, name, s)?;
            }
            obo::Col::Lgl(v) => {
                let mut b = OwnedLogicalSexp::new(v.len())?;
                for (j, x) in v.iter().enumerate() {
                    match x {
                        Some(x) => b.set_elt(j, *x)?,
                        None => b.set_na(j)?,
                    }
                }
                l.set_name_and_value(i, name, b)?;
            }
            obo::Col::Int(v) => {
                l.set_name_and_value(i, name, OwnedIntegerSexp::try_from_slice(v)?)?
            }
        }
    }
    Ok(l)
}
