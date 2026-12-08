# Test fixtures for magic-r-enrich (synthetic; no real data)

- `genesets_valid.tsv`: a valid `genesets.tsv.gz`-format table (uncompressed), three rows
  (VEGFA, TP53, MDM2) for one made-up set in each of the seven `db_key`s; the `hallmark` rows
  have an empty `subcollection`. `tests/checks.sh` validates it as is (must pass) and derives
  one defective variant per negative test from it (one defect each), in the scratch directory.
- `string_toy/`: STRING-format links, info and aliases files for a made-up taxon `9999` with
  five proteins. `9999.P5` has no `Ensembl_gene` alias (its edge must be dropped); the pair
  P2-P4 scores 300 (below the default floor 400); P3-P4 scores exactly 400 (kept). Every link is
  listed in both directions, as in STRING. `expected_edges.tsv` and `expected_nodes.tsv` are the
  exact expected outputs (uncompressed). Created by hand with `printf ... | gzip -n`.
