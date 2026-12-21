# Example data

- `mini.obo`, `mini.obo.gz`: a toy ontology with invented ids, for examples
  and tests.

## Cancer excerpts

Used by `vignettes/cancer.qmd`. Each file is a subset of the source release:
its header, the selected `[Term]` stanzas and the `[Typedef]` stanzas they
use, copied from the source text with every `property_value:` and
`intersection_of:` line removed from the stanzas (obor reads neither).
Rebuild them with

```sh
Rscript inst/scripts/make-cancer-extdata.R <dir with ncit.obo, mondo.obo, hp.obo>
```

| File | Source | `data-version` | Selection | Terms | License (as stated in the source header) |
| :--- | :--- | :--- | :--- | ---: | :--- |
| `ncit-neoplasm-excerpt.obo.gz` | NCI Thesaurus OBO Edition, <http://purl.obolibrary.org/obo/ncit.obo> | `releases/2026-03-19` (`owl:versionInfo` 26.02d) | the 656 `oncotree_slim` terms and all their `is_a` ancestors | 1,698 | none stated; see <https://obofoundry.org/ontology/ncit.html> |
| `mondo-cancer-excerpt.obo.gz` | Mondo Disease Ontology, <http://purl.obolibrary.org/obo/mondo.obo> | `releases/2026-12-01` | *cancer* (`MONDO:0004992`) and two levels of `is_a` descendants | 310 | `terms:license` <http://creativecommons.org/licenses/by/4.0/> |
| `hp-neoplasm-excerpt.obo.gz` | Human Phenotype Ontology, <http://purl.obolibrary.org/obo/hp.obo> | `hp/releases/2026-12-09` | *Neoplasm* (`HP:0002664`) and all its `is_a` descendants | 715 | `terms:license` <https://hpo.jax.org/app/license> |
