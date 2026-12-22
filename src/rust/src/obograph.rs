// Assisted-by: Claude (Anthropic). See "AI use" in README.md.

//! OBO Graphs JSON parsing into the same tables as `obo::parse`.
//!
//! Maps the OWL-flavored JSON back to OBO conventions: OBO PURLs become
//! CURIEs, relation IRIs become their `oboInOwl#shorthand` (`part_of`), and
//! the "terms merged" placeholder classes that encode `alt_id` are dropped.

use std::borrow::Cow;
use std::collections::{HashMap, HashSet};
use std::io::BufRead;

use serde::{Deserialize, Deserializer};

use crate::obo::{spec, Table, TABLES, V};

const OBO: &str = "http://purl.obolibrary.org/obo/";
const NAMESPACE: &str = "http://www.geneontology.org/formats/oboInOwl#hasOBONamespace";
const SHORTHAND: &str = "http://www.geneontology.org/formats/oboInOwl#shorthand";
const ALT_ID: &str = "http://www.geneontology.org/formats/oboInOwl#hasAlternativeId";
const CONSIDER: &str = "http://www.geneontology.org/formats/oboInOwl#consider";
const FORMAT_VERSION: &str = "http://www.geneontology.org/formats/oboInOwl#hasOBOFormatVersion";
const REPLACED_BY: &str = "http://purl.obolibrary.org/obo/IAO_0100001";
const OBSOLESCENCE_REASON: &str = "http://purl.obolibrary.org/obo/IAO_0000231";
const TERMS_MERGED: &str = "http://purl.obolibrary.org/obo/IAO_0000227";
const RDFS_LABEL: &str = "http://www.w3.org/2000/01/rdf-schema#label";
const RDFS_COMMENT: &str = "http://www.w3.org/2000/01/rdf-schema#comment";

/// Missing and `null` both mean "empty".
fn null_default<'de, D: Deserializer<'de>, T: Default + Deserialize<'de>>(
    d: D,
) -> Result<T, D::Error> {
    Ok(Option::<T>::deserialize(d)?.unwrap_or_default())
}

#[derive(Deserialize)]
struct Document {
    #[serde(default, deserialize_with = "null_default")]
    graphs: Vec<Graph>,
}

#[derive(Deserialize)]
struct Graph {
    id: Option<String>,
    #[serde(default, deserialize_with = "null_default")]
    nodes: Vec<Node>,
    #[serde(default, deserialize_with = "null_default")]
    edges: Vec<Edge>,
    #[serde(default, deserialize_with = "null_default")]
    meta: Meta,
}

#[derive(Deserialize)]
struct Node {
    id: String,
    #[serde(rename = "type")]
    ty: Option<String>,
    #[serde(rename = "propertyType")]
    property_type: Option<String>,
    lbl: Option<String>,
    #[serde(default, deserialize_with = "null_default")]
    meta: Meta,
}

#[derive(Deserialize, Default)]
struct Meta {
    definition: Option<Definition>,
    #[serde(default, deserialize_with = "null_default")]
    comments: Vec<String>,
    #[serde(default, deserialize_with = "null_default")]
    subsets: Vec<String>,
    #[serde(default, deserialize_with = "null_default")]
    xrefs: Vec<Xref>,
    #[serde(default, deserialize_with = "null_default")]
    synonyms: Vec<Synonym>,
    #[serde(
        rename = "basicPropertyValues",
        default,
        deserialize_with = "null_default"
    )]
    basic_property_values: Vec<PropertyValue>,
    version: Option<String>,
    #[serde(default, deserialize_with = "null_default")]
    deprecated: bool,
}

impl Meta {
    fn values<'a>(&'a self, pred: &'a str) -> impl Iterator<Item = &'a str> {
        self.basic_property_values
            .iter()
            .filter(move |p| p.pred == pred)
            .map(|p| p.val.as_str())
    }

    fn value(&self, pred: &str) -> Option<&str> {
        let p = self.basic_property_values.iter().find(|p| p.pred == pred)?;
        Some(&p.val)
    }
}

#[derive(Deserialize)]
struct Definition {
    val: Option<String>,
    #[serde(default, deserialize_with = "null_default")]
    xrefs: Vec<String>,
}

#[derive(Deserialize)]
struct Xref {
    val: String,
    lbl: Option<String>,
    #[serde(default, deserialize_with = "null_default")]
    meta: Meta,
}

#[derive(Deserialize)]
struct Synonym {
    pred: String,
    val: String,
    #[serde(rename = "synonymType")]
    synonym_type: Option<String>,
}

#[derive(Deserialize)]
struct PropertyValue {
    pred: String,
    val: String,
}

#[derive(Deserialize)]
struct Edge {
    sub: String,
    pred: String,
    obj: String,
}

/// `http://purl.obolibrary.org/obo/GO_0008150` -> `GO:0008150`; other IRIs unchanged.
fn contract(iri: &str) -> Cow<'_, str> {
    match iri.strip_prefix(OBO) {
        Some(local) if !local.contains(['/', '#']) => match local.split_once('_') {
            Some((prefix, rest)) => Cow::Owned(format!("{prefix}:{rest}")),
            None => Cow::Borrowed(iri),
        },
        _ => Cow::Borrowed(iri),
    }
}

/// A CURIE if `iri` is an OBO PURL, else the part after the last `#` or `/`
/// (`.../go#goslim_generic` -> `goslim_generic`).
fn short(iri: &str) -> Cow<'_, str> {
    match contract(iri) {
        Cow::Borrowed(s) if s.contains("://") => {
            Cow::Borrowed(s.rsplit(['#', '/']).next().unwrap_or(s))
        }
        c => c,
    }
}

/// `go.owl` -> `go`.
fn ontology_name(graph_id: &str) -> &str {
    let base = graph_id.rsplit('/').next().unwrap_or(graph_id);
    [".owl", ".json", ".obo"]
        .iter()
        .find_map(|ext| base.strip_suffix(ext))
        .unwrap_or(base)
}

/// The OBO `data-version` the OWL API writes for a version IRI:
/// `http://purl.obolibrary.org/obo/go/releases/2026-07-26/go.owl` -> `releases/2026-07-26`.
fn data_version<'a>(version: &'a str, ont: Option<&str>) -> &'a str {
    ont.and_then(|o| {
        version
            .strip_prefix(OBO)?
            .strip_prefix(o)?
            .strip_prefix('/')?
            .strip_suffix(&format!("/{o}.owl"))
    })
    .unwrap_or(version)
}

pub struct Parsed {
    pub parsed: crate::obo::Parsed,
    /// Graphs in the document; only the first is read.
    pub n_graphs: usize,
}

/// Parse an OBO Graphs JSON document from `reader` into the `obo::TABLES` tables.
pub fn parse(
    mut reader: Box<dyn BufRead>,
    tables: &[&str],
    include_obsolete: bool,
) -> Result<Parsed, String> {
    // ponytail: whole-document read; serde_json's from_slice is much faster than from_reader
    let mut buf = Vec::new();
    reader.read_to_end(&mut buf).map_err(|e| e.to_string())?;
    let doc: Document = serde_json::from_slice(&buf).map_err(|e| format!("invalid JSON: {e}"))?;
    drop(buf);
    let n_graphs = doc.graphs.len();
    let g = doc
        .graphs
        .into_iter()
        .next()
        .ok_or("no graphs in OBO Graphs document")?;

    let mut t: Vec<(&'static str, Table)> = TABLES
        .iter()
        .map(|n| (*n, Table::new(spec(n), tables.contains(n))))
        .collect();
    let shorthand: HashMap<&str, &str> = g
        .nodes
        .iter()
        .filter(|n| n.ty.as_deref() == Some("PROPERTY"))
        .filter_map(|n| Some((n.id.as_str(), n.meta.value(SHORTHAND)?)))
        .collect();
    let relation = |iri: &str| -> String {
        shorthand
            .get(iri)
            .map_or_else(|| contract(iri).into_owned(), |s| s.to_string())
    };

    let ont = g.id.as_deref().map(ontology_name);
    let h = &mut t[0].1;
    if let Some(o) = ont {
        h.row(&[V::S(Some("ontology")), V::S(Some(o))]);
    }
    if let Some(v) = &g.meta.version {
        h.row(&[V::S(Some("data-version")), V::S(Some(data_version(v, ont)))]);
    }
    for p in &g.meta.basic_property_values {
        let tag = match p.pred.as_str() {
            FORMAT_VERSION => "format-version".into(),
            RDFS_COMMENT => "remark".into(),
            pred => match shorthand.get(pred) {
                Some(s) => (*s).into(),
                None => short(pred),
            },
        };
        h.row(&[V::S(Some(&tag)), V::S(Some(&contract(&p.val)))]);
    }

    let mut kept: HashSet<&str> = HashSet::new();
    let mut alt_ids: HashSet<String> = HashSet::new();
    let mut merged: Vec<(&str, &str)> = Vec::new();
    for n in &g.nodes {
        let m = &n.meta;
        match n.ty.as_deref() {
            Some("CLASS") => {}
            None if n.id.starts_with(OBO) => {}
            Some("PROPERTY") => {
                typedef(
                    n,
                    shorthand.get(n.id.as_str()).copied(),
                    &mut t[8].1,
                    include_obsolete,
                );
                continue;
            }
            _ => continue, // ponytail: individuals, as in read_obo()
        }
        if m.deprecated && m.value(OBSOLESCENCE_REASON) == Some(TERMS_MERGED) {
            // The OWL encoding of an alt_id: a deprecated stub pointing at the real term.
            if let Some(target) = m.value(REPLACED_BY) {
                merged.push((&n.id, target));
            }
            continue;
        }
        if m.deprecated && !include_obsolete {
            continue;
        }
        kept.insert(&n.id);
        term(n, &mut t, &mut alt_ids);
    }
    // Stubs whose alt_id the target term doesn't already list (OWL API output lists both).
    for (stub, target) in merged {
        let alt = contract(stub);
        if kept.contains(target) && !alt_ids.contains(alt.as_ref()) {
            t[5].1
                .row(&[V::S(Some(&contract(target))), V::S(Some(&alt))]);
        }
    }
    for e in &g.edges {
        if !kept.contains(e.sub.as_str()) {
            continue;
        }
        let rel = if e.pred == "is_a" {
            "is_a".to_owned()
        } else {
            relation(&e.pred)
        };
        t[2].1.row(&[
            V::S(Some(&contract(&e.sub))),
            V::S(Some(&contract(&e.obj))),
            V::S(Some(&rel)),
        ]);
    }

    Ok(Parsed {
        parsed: crate::obo::Parsed {
            tables: t,
            errors: Vec::new(),
        },
        n_graphs,
    })
}

fn term(n: &Node, t: &mut [(&'static str, Table)], alt_ids: &mut HashSet<String>) {
    let m = &n.meta;
    let id = contract(&n.id);
    let id = Some(id.as_ref());
    t[1].1.row(&[
        V::S(id),
        V::S(n.lbl.as_deref()),
        V::S(m.value(NAMESPACE)),
        V::S(m.definition.as_ref().and_then(|d| d.val.as_deref())),
        V::S(m.comments.first().map(String::as_str)),
        V::B(Some(m.deprecated)),
    ]);
    for s in &m.synonyms {
        // `hasExactSynonym` (or the full oboInOwl IRI) -> `EXACT`
        let pred = s.pred.rsplit('#').next().unwrap_or(&s.pred);
        let scope = pred
            .trim_start_matches("has")
            .trim_end_matches("Synonym")
            .to_uppercase();
        t[3].1.row(&[
            V::S(id),
            V::S(Some(&s.val)),
            V::S(Some(&scope)),
            V::S(s.synonym_type.as_deref().map(short).as_deref()),
        ]);
    }
    for x in m.definition.iter().flat_map(|d| &d.xrefs) {
        t[4].1.row(&[
            V::S(id),
            V::S(Some(x)),
            V::S(None),
            V::S(Some("definition")),
        ]);
    }
    for x in &m.xrefs {
        let desc = x.lbl.as_deref().or_else(|| x.meta.value(RDFS_LABEL));
        t[4].1
            .row(&[V::S(id), V::S(Some(&x.val)), V::S(desc), V::S(Some("term"))]);
    }
    for a in m.values(ALT_ID) {
        let a = contract(a);
        t[5].1.row(&[V::S(id), V::S(Some(&a))]);
        alt_ids.insert(a.into_owned());
    }
    for s in &m.subsets {
        t[6].1.row(&[V::S(id), V::S(Some(&short(s)))]);
    }
    for p in &m.basic_property_values {
        let kind = match p.pred.as_str() {
            REPLACED_BY => "replaced_by",
            CONSIDER => "consider",
            _ => continue,
        };
        t[7].1
            .row(&[V::S(id), V::S(Some(&contract(&p.val))), V::S(Some(kind))]);
    }
}

/// OBO typedefs are object/data properties, or annotation properties that keep
/// an OBO `shorthand` (`is_metadata_tag` typedefs). Other annotation properties
/// encode subsetdefs, synonymtypedefs and OWL vocabulary.
fn typedef(n: &Node, shorthand: Option<&str>, t: &mut Table, include_obsolete: bool) {
    if n.property_type.as_deref() == Some("ANNOTATION") && shorthand.is_none() {
        return;
    }
    let m = &n.meta;
    if m.deprecated && !include_obsolete {
        return;
    }
    let iri = contract(&n.id);
    let curie = (iri != n.id).then_some(&*iri);
    let id = shorthand.unwrap_or(&iri);
    t.row(&[
        V::S(Some(id)),
        V::S(n.lbl.as_deref()),
        V::S(curie),
        V::S(m.value(NAMESPACE)),
        V::B(None),
        V::B(None),
        V::B(Some(m.deprecated)),
    ]);
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::obo::Col;

    const DOC: &str = r#"{"graphs": [{
      "id": "http://purl.obolibrary.org/obo/t.owl",
      "meta": {
        "version": "http://purl.obolibrary.org/obo/t/2026-01-01/t.owl",
        "basicPropertyValues": [
          {"pred": "http://www.geneontology.org/formats/oboInOwl#default-namespace", "val": "t_ns"},
          {"pred": "http://www.geneontology.org/formats/oboInOwl#hasOBOFormatVersion", "val": "1.2"}
        ]
      },
      "nodes": [
        {"id": "http://purl.obolibrary.org/obo/T_1", "lbl": "root", "type": "CLASS",
         "meta": {"definition": {"val": "The root.", "xrefs": ["PMID:1"]}}},
        {"id": "http://purl.obolibrary.org/obo/T_2", "lbl": "child", "type": "CLASS",
         "meta": {
           "subsets": ["http://purl.obolibrary.org/obo/t#slim"],
           "synonyms": [{"pred": "hasExactSynonym", "val": "kid",
                         "synonymType": "http://purl.obolibrary.org/obo/t#abbrev"}],
           "xrefs": [{"val": "X:9", "meta": {"basicPropertyValues": [
             {"pred": "http://www.w3.org/2000/01/rdf-schema#label", "val": "nine"}]}}],
           "basicPropertyValues": [
             {"pred": "http://www.geneontology.org/formats/oboInOwl#hasOBONamespace", "val": "other"},
             {"pred": "http://www.geneontology.org/formats/oboInOwl#hasAlternativeId", "val": "T:22"}
           ]}},
        {"id": "http://purl.obolibrary.org/obo/T_3", "lbl": "old", "type": "CLASS",
         "meta": {"deprecated": true, "basicPropertyValues": [
           {"pred": "http://purl.obolibrary.org/obo/IAO_0100001", "val": "http://purl.obolibrary.org/obo/T_2"}]}},
        {"id": "http://purl.obolibrary.org/obo/T_23", "type": "CLASS",
         "meta": {"deprecated": true, "basicPropertyValues": [
           {"pred": "http://purl.obolibrary.org/obo/IAO_0000231", "val": "http://purl.obolibrary.org/obo/IAO_0000227"},
           {"pred": "http://purl.obolibrary.org/obo/IAO_0100001", "val": "http://purl.obolibrary.org/obo/T_2"}]}},
        {"id": "http://purl.obolibrary.org/obo/BFO_0000050", "lbl": "part of", "type": "PROPERTY",
         "propertyType": "OBJECT", "meta": {"basicPropertyValues": [
           {"pred": "http://www.geneontology.org/formats/oboInOwl#shorthand", "val": "part_of"}]}},
        {"id": "http://www.w3.org/2000/01/rdf-schema#label", "type": "PROPERTY", "propertyType": "ANNOTATION"},
        {"id": "http://example.org/i1", "type": "INDIVIDUAL"}
      ],
      "edges": [
        {"sub": "http://purl.obolibrary.org/obo/T_2", "pred": "is_a", "obj": "http://purl.obolibrary.org/obo/T_1"},
        {"sub": "http://purl.obolibrary.org/obo/T_2", "pred": "http://purl.obolibrary.org/obo/BFO_0000050",
         "obj": "http://purl.obolibrary.org/obo/T_1"},
        {"sub": "http://purl.obolibrary.org/obo/BFO_0000050", "pred": "subPropertyOf", "obj": "http://x.org/p"}
      ]
    }, {"id": "second", "nodes": null}]}"#;

    fn run(doc: &str, tables: &[&str], include_obsolete: bool) -> Result<Parsed, String> {
        parse(
            Box::new(std::io::Cursor::new(doc.to_owned())),
            tables,
            include_obsolete,
        )
    }

    fn col<'a>(p: &'a Parsed, table: &str, col: &str) -> &'a Col {
        let t = &p.parsed.tables.iter().find(|x| x.0 == table).unwrap().1;
        &t.cols.iter().find(|x| x.0 == col).unwrap().1
    }

    fn strs<'a>(p: &'a Parsed, table: &str, c: &str) -> Vec<Option<&'a str>> {
        match col(p, table, c) {
            Col::Str(v) => v.iter().map(|s| s.as_deref()).collect(),
            _ => panic!("not a string column"),
        }
    }

    #[test]
    fn maps_graph_to_obo_tables() {
        let p = run(DOC, &TABLES, true).unwrap();
        assert_eq!(p.n_graphs, 2);
        assert_eq!(
            strs(&p, "terms", "id"),
            [Some("T:1"), Some("T:2"), Some("T:3")]
        );
        assert_eq!(strs(&p, "terms", "namespace")[1], Some("other"));
        assert_eq!(strs(&p, "terms", "definition")[0], Some("The root."));
        assert_eq!(strs(&p, "edges", "to"), [Some("T:1"), Some("T:1")]);
        assert_eq!(
            strs(&p, "edges", "relation"),
            [Some("is_a"), Some("part_of")]
        );
        assert_eq!(strs(&p, "synonyms", "scope"), [Some("EXACT")]);
        assert_eq!(strs(&p, "synonyms", "type"), [Some("abbrev")]);
        assert_eq!(
            strs(&p, "xrefs", "source"),
            [Some("definition"), Some("term")]
        );
        assert_eq!(strs(&p, "xrefs", "description"), [None, Some("nine")]);
        // T:22 from hasAlternativeId, T:23 from the "terms merged" stub
        assert_eq!(strs(&p, "alt_ids", "alt_id"), [Some("T:22"), Some("T:23")]);
        assert_eq!(strs(&p, "subsets", "subset"), [Some("slim")]);
        assert_eq!(strs(&p, "replacements", "replacement"), [Some("T:2")]);
        assert_eq!(strs(&p, "typedefs", "id"), [Some("part_of")]);
        assert_eq!(strs(&p, "typedefs", "curie"), [Some("BFO:0000050")]);
        assert!(matches!(col(&p, "typedefs", "is_transitive"), Col::Lgl(v) if v == &[None]));
        assert_eq!(
            strs(&p, "header", "tag"),
            [
                Some("ontology"),
                Some("data-version"),
                Some("default-namespace"),
                Some("format-version")
            ]
        );
        assert_eq!(
            strs(&p, "header", "value")[..2],
            [Some("t"), Some("2026-01-01")]
        );
    }

    #[test]
    fn drops_obsolete_and_unrequested_tables() {
        let p = run(DOC, &["terms"], false).unwrap();
        assert_eq!(strs(&p, "terms", "id"), [Some("T:1"), Some("T:2")]);
        assert_eq!(p.parsed.tables[2].1.nrow(), 0);
    }

    #[test]
    fn rejects_bad_json() {
        assert!(run("{\"graphs\": [", &TABLES, true).is_err());
        assert!(run("{\"graphs\": []}", &TABLES, true).is_err());
    }

    #[test]
    fn contracts_obo_purls_only() {
        assert_eq!(
            contract("http://purl.obolibrary.org/obo/GO_0008150"),
            "GO:0008150"
        );
        assert_eq!(
            contract("http://purl.obolibrary.org/obo/NCBITaxon_9606"),
            "NCBITaxon:9606"
        );
        for iri in [
            "http://purl.obolibrary.org/obo/go#goslim_generic",
            "http://example.org/A_1",
            "GO:1",
        ] {
            assert_eq!(contract(iri), iri);
        }
        assert_eq!(
            short("http://purl.obolibrary.org/obo/go#goslim_generic"),
            "goslim_generic"
        );
    }
}
