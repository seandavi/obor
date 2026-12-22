// Assisted-by: Claude (Anthropic). See "AI use" in README.md.

//! OBO 1.4 parsing and columnar projection, independent of R.
//!
//! `parse` streams frames through fastobo's `SequentialParser` and appends
//! rows to plain column vectors; `lib.rs` turns those into R vectors.

use std::fs::File;
use std::io::{BufRead, BufReader};

use fastobo::ast::{Frame, Ident, TermClause, TermFrame, TypedefClause, TypedefFrame};
use fastobo::error::{Error, SyntaxError};
use fastobo::parser::SequentialParser;
use fastobo::semantics::OboClause;
use fastobo::syntax::pest::error::LineColLocation;

/// One column of a table.
pub enum Col {
    Str(Vec<Option<String>>),
    /// `None` is NA: OBO Graphs JSON has no transitivity/symmetry flags.
    Lgl(Vec<Option<bool>>),
    Int(Vec<i32>),
}

/// A cell value pushed by `Table::row`.
pub enum V<'a> {
    S(Option<&'a str>),
    B(Option<bool>),
}

/// A named set of equal-length columns.
pub struct Table {
    pub cols: Vec<(&'static str, Col)>,
    /// `false` when the caller did not ask for this table: rows are dropped.
    keep: bool,
}

impl Table {
    /// `spec` lists column names; a leading `?` marks a logical column.
    pub(crate) fn new(spec: &[&'static str], keep: bool) -> Self {
        let cols = spec
            .iter()
            .map(|n| match n.strip_prefix('?') {
                Some(n) => (n, Col::Lgl(Vec::new())),
                None => (*n, Col::Str(Vec::new())),
            })
            .collect();
        Table { cols, keep }
    }

    pub(crate) fn row(&mut self, vals: &[V]) {
        if !self.keep {
            return;
        }
        debug_assert_eq!(vals.len(), self.cols.len());
        for ((_, col), v) in self.cols.iter_mut().zip(vals) {
            match (col, v) {
                (Col::Str(c), V::S(s)) => c.push(s.map(str::to_owned)),
                (Col::Lgl(c), V::B(b)) => c.push(*b),
                _ => unreachable!("column type mismatch"),
            }
        }
    }

    #[cfg(test)]
    pub fn nrow(&self) -> usize {
        match &self.cols[0].1 {
            Col::Str(c) => c.len(),
            Col::Lgl(c) => c.len(),
            Col::Int(c) => c.len(),
        }
    }
}

/// A frame that failed to parse.
pub struct ParseError {
    pub line: usize,
    pub column: usize,
    pub message: String,
}

/// The `errors` table: one row per skipped frame.
pub fn errors_table(e: &[ParseError]) -> Table {
    let int = |f: fn(&ParseError) -> usize| {
        Col::Int(
            e.iter()
                .map(|x| i32::try_from(f(x)).unwrap_or(i32::MAX))
                .collect(),
        )
    };
    Table {
        cols: vec![
            ("line", int(|x| x.line)),
            ("column", int(|x| x.column)),
            (
                "message",
                Col::Str(e.iter().map(|x| Some(x.message.clone())).collect()),
            ),
        ],
        keep: true,
    }
}

/// Every table `read_obo()` can return, in a fixed order.
pub const TABLES: [&str; 9] = [
    "header",
    "terms",
    "edges",
    "synonyms",
    "xrefs",
    "alt_ids",
    "subsets",
    "replacements",
    "typedefs",
];

pub struct Parsed {
    /// Same order as `TABLES`.
    pub tables: Vec<(&'static str, Table)>,
    pub errors: Vec<ParseError>,
}

pub struct Options<'a> {
    pub tables: &'a [&'a str],
    pub include_obsolete: bool,
    /// Stop at the first bad frame instead of skipping it.
    pub strict: bool,
    /// Parser threads; 1 = sequential. Ignored (sequential) on wasm32.
    pub threads: usize,
}

/// Open a file, transparently gunzipping it if it starts with the gzip magic bytes.
pub fn open(path: &str) -> std::io::Result<Box<dyn BufRead>> {
    let mut r = BufReader::with_capacity(1 << 16, File::open(path)?);
    let gz = r.fill_buf()?.starts_with(&[0x1f, 0x8b]);
    Ok(if gz {
        Box::new(BufReader::with_capacity(
            1 << 16,
            flate2::read::MultiGzDecoder::new(r),
        ))
    } else {
        Box::new(r)
    })
}

pub(crate) fn spec(name: &str) -> &'static [&'static str] {
    match name {
        "header" => &["tag", "value"],
        "terms" => &[
            "id",
            "name",
            "namespace",
            "definition",
            "comment",
            "?is_obsolete",
        ],
        "edges" => &["from", "to", "relation"],
        "synonyms" => &["id", "synonym", "scope", "type"],
        "xrefs" => &["id", "xref", "description", "source"],
        "alt_ids" => &["id", "alt_id"],
        "subsets" => &["id", "subset"],
        "replacements" => &["id", "replacement", "kind"],
        "typedefs" => &[
            "id",
            "name",
            "curie",
            "namespace",
            "?is_transitive",
            "?is_symmetric",
            "?is_obsolete",
        ],
        _ => unreachable!(),
    }
}

type Frames = Box<dyn Iterator<Item = Result<Frame, Error>>>;

#[cfg(not(target_arch = "wasm32"))]
fn frames(reader: Box<dyn BufRead>, threads: usize) -> Frames {
    use fastobo::parser::{Parser, ThreadedParser};
    match std::num::NonZeroUsize::new(threads) {
        Some(n) if n.get() > 1 => {
            let mut p = ThreadedParser::with_threads(reader, n);
            // Ordered mode keeps file order and, unlike unordered mode, keeps
            // going after a bad frame, which strict = FALSE relies on.
            p.ordered(true);
            Box::new(p)
        }
        _ => Box::new(SequentialParser::from(reader)),
    }
}

#[cfg(target_arch = "wasm32")]
fn frames(reader: Box<dyn BufRead>, _threads: usize) -> Frames {
    Box::new(SequentialParser::from(reader))
}

fn location(e: &Error) -> (usize, usize) {
    if let Error::SyntaxError {
        error: SyntaxError::ParserError { error },
    } = e
    {
        match error.line_col {
            LineColLocation::Pos((l, c)) | LineColLocation::Span((l, c), _) => return (l, c),
        }
    }
    (0, 0)
}

/// Parse an OBO document from `reader` into tables.
pub fn parse(reader: Box<dyn BufRead>, opt: &Options) -> Result<Parsed, String> {
    let mut t: Vec<(&'static str, Table)> = TABLES
        .iter()
        .map(|n| (*n, Table::new(spec(n), opt.tables.contains(n))))
        .collect();
    let mut errors = Vec::new();

    for frame in frames(reader, opt.threads) {
        match frame {
            Ok(Frame::Header(h)) => {
                for c in h.iter() {
                    // ponytail: value = Display minus "tag: "; good enough for header metadata
                    let s = c.to_string();
                    let value = s.split_once(": ").map_or("", |x| x.1);
                    t[0].1.row(&[V::S(Some(c.tag())), V::S(Some(value))]);
                }
            }
            Ok(Frame::Term(f)) => term(&f, &mut t, opt.include_obsolete),
            Ok(Frame::Typedef(f)) => typedef(&f, &mut t[8].1, opt.include_obsolete),
            Ok(Frame::Instance(_)) => {} // ponytail: instances are rare in OBO Foundry files; add a table when asked
            Err(e) => {
                let (line, column) = location(&e);
                let message = e.to_string();
                if opt.strict {
                    return Err(message);
                }
                errors.push(ParseError {
                    line,
                    column,
                    message,
                });
            }
        }
    }
    Ok(Parsed { tables: t, errors })
}

fn term(f: &TermFrame, t: &mut [(&'static str, Table)], include_obsolete: bool) {
    let clauses = f.clauses();
    let obsolete = clauses
        .iter()
        .any(|c| matches!(c.as_inner(), TermClause::IsObsolete(true)));
    if obsolete && !include_obsolete {
        return;
    }
    let id = sub_ident(f.id().as_inner());
    let id = Some(id.as_str());
    let (mut name, mut ns, mut def, mut comment) = (None, None, None, None);

    for c in clauses {
        match c.as_inner() {
            TermClause::Name(n) => {
                name.get_or_insert_with(|| n.as_str().to_owned());
            }
            TermClause::Namespace(n) => {
                ns.get_or_insert_with(|| sub_ident(&**n));
            }
            TermClause::Def(d) => {
                def.get_or_insert_with(|| d.text().as_str().to_owned());
                for x in d.xrefs().iter() {
                    xref(&mut t[4].1, id, x, "definition");
                }
            }
            TermClause::Comment(s) => {
                comment.get_or_insert_with(|| s.as_str().to_owned());
            }
            TermClause::IsA(p) => {
                t[2].1
                    .row(&[V::S(id), V::S(Some(&sub_ident(&**p))), V::S(Some("is_a"))])
            }
            TermClause::Relationship(r, p) => t[2].1.row(&[
                V::S(id),
                V::S(Some(&sub_ident(&**p))),
                V::S(Some(&sub_ident(&**r))),
            ]),
            TermClause::Synonym(s) => t[3].1.row(&[
                V::S(id),
                V::S(Some(s.description().as_str())),
                V::S(Some(&s.scope().to_string())),
                V::S(s.ty().map(sub_ident).as_deref()),
            ]),
            TermClause::Xref(x) => xref(&mut t[4].1, id, x, "term"),
            TermClause::AltId(a) => t[5].1.row(&[V::S(id), V::S(Some(&ident(a)))]),
            TermClause::Subset(s) => t[6].1.row(&[V::S(id), V::S(Some(&sub_ident(&**s)))]),
            TermClause::ReplacedBy(r) => t[7].1.row(&[
                V::S(id),
                V::S(Some(&sub_ident(&**r))),
                V::S(Some("replaced_by")),
            ]),
            TermClause::Consider(r) => t[7].1.row(&[
                V::S(id),
                V::S(Some(&sub_ident(&**r))),
                V::S(Some("consider")),
            ]),
            _ => {}
        }
    }
    t[1].1.row(&[
        V::S(id),
        V::S(name.as_deref()),
        V::S(ns.as_deref()),
        V::S(def.as_deref()),
        V::S(comment.as_deref()),
        V::B(Some(obsolete)),
    ]);
}

/// An identifier's value without OBO escapes (`Display` re-escapes, e.g. `35\\:1`).
pub(crate) fn ident(i: &Ident) -> String {
    match i {
        Ident::Prefixed(p) => format!("{}:{}", p.prefix(), p.local()),
        Ident::Unprefixed(u) => u.as_str().to_owned(),
        Ident::Url(u) => u.as_str().to_owned(),
    }
}

fn sub_ident<I: AsRef<Ident>>(i: &I) -> String {
    ident(i.as_ref())
}

fn xref(t: &mut Table, id: Option<&str>, x: &fastobo::ast::Xref, source: &str) {
    t.row(&[
        V::S(id),
        V::S(Some(&ident(x.id()))),
        V::S(x.description().map(|d| d.as_str())),
        V::S(Some(source)),
    ]);
}

fn typedef(f: &TypedefFrame, t: &mut Table, include_obsolete: bool) {
    let (mut name, mut ns, mut ro) = (None, None, None);
    let (mut trans, mut sym, mut obs) = (false, false, false);
    for c in f.clauses() {
        match c.as_inner() {
            TypedefClause::Name(n) => {
                name.get_or_insert_with(|| n.as_str().to_owned());
            }
            TypedefClause::Namespace(n) => {
                ns.get_or_insert_with(|| sub_ident(&**n));
            }
            TypedefClause::Xref(x) => {
                if let Ident::Prefixed(p) = x.id() {
                    if matches!(p.prefix(), "RO" | "BFO") {
                        ro.get_or_insert_with(|| ident(x.id()));
                    }
                }
            }
            TypedefClause::IsTransitive(b) => trans = *b,
            TypedefClause::IsSymmetric(b) => sym = *b,
            TypedefClause::IsObsolete(b) => obs = *b,
            _ => {}
        }
    }
    if obs && !include_obsolete {
        return;
    }
    let id = sub_ident(f.id().as_inner());
    let curie = match f.id().as_inner().as_ref() {
        Ident::Prefixed(_) => Some(id.as_str()),
        _ => ro.as_deref(),
    };
    t.row(&[
        V::S(Some(&id)),
        V::S(name.as_deref()),
        V::S(curie),
        V::S(ns.as_deref()),
        V::B(Some(trans)),
        V::B(Some(sym)),
        V::B(Some(obs)),
    ]);
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Read;

    const DOC: &str = r#"format-version: 1.4
ontology: test
default-namespace: test_ns

[Term]
id: T:1
name: root
def: "The root." [PMID:1]

[Term]
id: T:2
name: child
namespace: other
synonym: "kid" EXACT []
xref: X:9 "nine"
alt_id: T:22
subset: slim
is_a: T:1
relationship: part_of T:1

[Term]
id: T:3
name: old
is_obsolete: true
replaced_by: T:2

[Typedef]
id: part_of
name: part of
is_transitive: true
"#;

    fn run(doc: &str, opt: &Options) -> Result<Parsed, String> {
        parse(Box::new(std::io::Cursor::new(doc.to_owned())), opt)
    }

    fn strs<'a>(p: &'a Parsed, table: &str, col: &str) -> Vec<Option<&'a str>> {
        let t = &p.tables.iter().find(|x| x.0 == table).unwrap().1;
        match &t.cols.iter().find(|x| x.0 == col).unwrap().1 {
            Col::Str(v) => v.iter().map(|s| s.as_deref()).collect(),
            _ => panic!("not a string column"),
        }
    }

    #[test]
    fn projects_every_table() {
        let p = run(
            DOC,
            &Options {
                tables: &TABLES,
                include_obsolete: true,
                strict: true,
                threads: 1,
            },
        )
        .unwrap();
        assert_eq!(
            strs(&p, "terms", "id"),
            [Some("T:1"), Some("T:2"), Some("T:3")]
        );
        assert_eq!(strs(&p, "terms", "definition")[0], Some("The root."));
        assert_eq!(
            strs(&p, "edges", "relation"),
            [Some("is_a"), Some("part_of")]
        );
        assert_eq!(strs(&p, "synonyms", "scope"), [Some("EXACT")]);
        assert_eq!(
            strs(&p, "xrefs", "source"),
            [Some("definition"), Some("term")]
        );
        assert_eq!(strs(&p, "xrefs", "description")[1], Some("nine"));
        assert_eq!(strs(&p, "replacements", "replacement"), [Some("T:2")]);
        assert_eq!(strs(&p, "typedefs", "name"), [Some("part of")]);
        assert!(strs(&p, "header", "tag").contains(&Some("default-namespace")));
    }

    #[test]
    fn drops_obsolete_and_unrequested_tables() {
        let p = run(
            DOC,
            &Options {
                tables: &["terms"],
                include_obsolete: false,
                strict: true,
                threads: 1,
            },
        )
        .unwrap();
        assert_eq!(p.tables[1].1.nrow(), 2);
        assert_eq!(p.tables[2].1.nrow(), 0);
    }

    #[test]
    fn strict_errors_and_lenient_skips() {
        let bad = DOC.replace("xref: X:9 \"nine\"", "xref: http://x.org/a\\:b");
        let all = Options {
            tables: &TABLES,
            include_obsolete: true,
            strict: true,
            threads: 1,
        };
        assert!(run(&bad, &all).is_err());
        let p = run(
            &bad,
            &Options {
                strict: false,
                ..all
            },
        )
        .unwrap();
        assert_eq!(p.errors.len(), 1);
        assert!(p.errors[0].line > 0);
        assert_eq!(p.tables[1].1.nrow(), 2); // the bad frame is skipped
    }

    #[test]
    fn ids_are_unescaped() {
        let doc = DOC.replace("xref: X:9 \"nine\"", "xref: Wikipedia:35\\:1");
        let opt = Options {
            tables: &TABLES,
            include_obsolete: true,
            strict: true,
            threads: 1,
        };
        let p = run(&doc, &opt).unwrap();
        assert!(strs(&p, "xrefs", "xref").contains(&Some("Wikipedia:35:1")));
    }

    #[test]
    fn threaded_matches_sequential() {
        let bad = DOC.replace("xref: X:9 \"nine\"", "xref: http://x.org/a\\:b");
        for doc in [DOC.to_owned(), bad] {
            let opt = |threads| Options {
                tables: &TABLES,
                include_obsolete: true,
                strict: false,
                threads,
            };
            let (a, b) = (run(&doc, &opt(1)).unwrap(), run(&doc, &opt(4)).unwrap());
            assert_eq!(a.errors.len(), b.errors.len());
            for (table, col) in [("terms", "id"), ("edges", "to"), ("xrefs", "xref")] {
                assert_eq!(strs(&a, table, col), strs(&b, table, col));
            }
        }
    }

    #[test]
    fn opens_gzip() {
        use std::io::Write;
        let dir = std::env::temp_dir().join(format!("obor-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("t.obo.gz");
        let mut gz =
            flate2::write::GzEncoder::new(File::create(&path).unwrap(), Default::default());
        gz.write_all(DOC.as_bytes()).unwrap();
        gz.finish().unwrap();
        let mut s = String::new();
        open(path.to_str().unwrap())
            .unwrap()
            .read_to_string(&mut s)
            .unwrap();
        assert_eq!(s, DOC);
        std::fs::remove_dir_all(dir).unwrap();
    }
}
