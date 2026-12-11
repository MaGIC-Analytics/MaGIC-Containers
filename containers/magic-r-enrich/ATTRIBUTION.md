# Attribution and licences of the bundled data (magic-r-enrich 1.0.1)

This file is installed as `/opt/magic/data/ATTRIBUTION.md` in the image
`ghcr.io/magic-analytics/magic-r-enrich:1.0.1`. It covers the tables under `/opt/magic/data/`:

```text
msigdb/human/genesets.tsv.gz   msigdb/mouse/genesets.tsv.gz   msigdb/MANIFEST.json
string/human/edges.tsv.gz      string/human/nodes.tsv.gz
string/mouse/edges.tsv.gz      string/mouse/nodes.tsv.gz      string/MANIFEST.json
```

The tables are derived works. Each section below names the source, its version, where it came
from, its licence, the copyright line, where the licence text was read and when, and what was
changed. Every licence statement below was read on the page named beside it on 2026-12-08;
where a page states no licence, or could not be reached, this file says so instead of naming a
licence. The R packages in the image keep their own licences (see their `DESCRIPTION` files
under `/opt/conda/lib/R/library/`).

## 1. Molecular Signatures Database (MSigDB) 2026.1

- **Source:** Molecular Signatures Database (MSigDB), release 2026.1 (human, `2026.1.Hs`),
  as packaged for the R package msigdbr 26.1.1:
  <https://zenodo.org/records/18968178/files/msigdb.2026.1.zip>
  (md5 `512ba99c6827141a9d471972b812d4ac`,
  sha256 `84c8ff3270db946ced2a7a4beacf866a3d4ce138af2cbdb1dae76eacb4d4c576`).
  Project page: <https://www.gsea-msigdb.org/gsea/msigdb/>.
- **Licence:** Creative Commons Attribution 4.0 International (CC BY 4.0),
  <https://creativecommons.org/licenses/by/4.0/>. The MSigDB licence terms apply it to "MSigDB
  versions v6.0 to v7.5.1, and v2022.1 and above" and add that "Some MSigDB gene sets are
  distributed with further restrictions" (KEGG MEDICUS, KEGG legacy and BioCarta; sections 2
  and 3).
- **Copyright:** © 2004-2025 Broad Institute, Inc., Massachusetts Institute of Technology, and
  Regents of the University of California (licence terms text; the page footer reads 2004-2026).
- **Licence text read:** <https://www.gsea-msigdb.org/gsea/msigdb_license_terms.jsp>,
  read 2026-12-08.
- **How to cite** (read on <https://www.gsea-msigdb.org/gsea/msigdb/index.jsp>, 2026-12-08):
  "To cite your use of the Molecular Signatures Database (MSigDB) please reference
  Subramanian, Tamayo, et al. (2005, PNAS) and one or more of the following as appropriate …
  and also the source for the gene set as listed on the gene set page":
  - Subramanian, Tamayo, et al. (2005), *PNAS*, <https://www.pnas.org/content/102/43/15545>
  - Liberzon, et al. (2011), *Bioinformatics*, <https://doi.org/10.1093/bioinformatics/btr260>
  - Liberzon, et al. (2015), *Cell Systems* (the hallmark collection),
    <https://www.ncbi.nlm.nih.gov/pmc/articles/PMC4707969/>
  The same page asks Mouse MSigDB users to cite Castanza, et al. (2023, *Nature Methods*);
  Mouse MSigDB is not bundled here (the mouse tables are ortholog mappings of the human sets).
- **Bundled collections:** H (hallmark, key `hallmark`); C2 without the four subcollections
  below (key `c2`: `CGP`, `CP`, `CP:PID`, `CP:WIKIPATHWAYS`); C2 `CP:KEGG_MEDICUS` (key `kegg`);
  C2 `CP:REACTOME` (key `reactome`); C5 `GO:BP`, `GO:MF`, `GO:CC` (keys `go_bp`, `go_mf`,
  `go_cc`). The exact codes and counts are in `msigdb/MANIFEST.json`.
- **What was changed:**
  1. The subcollections `CP:KEGG_LEGACY` and `CP:BIOCARTA` were removed (section 3).
  2. Only the collections and subcollections listed above were exported; all others (C1, C3,
     C4, C6, C7, C8, C9, C5 `HPO`) are absent.
  3. Rows without an Ensembl gene ID or without a gene symbol were dropped, and rows identical in
     all six columns were written once; the counts per species and key are in
     `msigdb/MANIFEST.json`.
  4. The mouse tables (`msigdb/mouse/`) are not MSigDB's mouse collections: they are the human
     collections mapped to mouse orthologs by msigdbr (`db_species = "HS"`,
     `species = "Mus musculus"`), using the babelgene ortholog table (section 5). Set names are
     the human ones. A few human sets have no mouse rows after mapping.
  5. The data were reformatted into one tab-separated table per species (`db_key`,
     `collection`, `subcollection`, `gs_name`, `ensembl_gene`, `gene_symbol`).

## 2. KEGG MEDICUS gene sets (MSigDB C2 `CP:KEGG_MEDICUS`, key `kegg`)

- **Source:** the MSigDB gene sets derived from the freely available subset of KEGG MEDICUS,
  recognisable by the `KEGG_MEDICUS_` prefix, MSigDB 2026.1 (as in section 1). KEGG MEDICUS:
  <https://www.genome.jp/kegg/medicus.html>.
- **Licence:** Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0),
  <https://creativecommons.org/licenses/by-sa/4.0/>.
- **Copyright:** "MSigDB gene sets derived from the freely available subset of KEGG MEDICUS are
  protected by copyright, (c) 2009- 2023 Kanehisa Laboratories, all rights reserved. They are
  provided for use in the MSigDB collection subject to the terms and conditions of the Creative
  Commons Attribution-ShareAlike 4.0 International License."
- **Licence text read:** <https://www.gsea-msigdb.org/gsea/msigdb_license_terms.jsp>,
  read 2026-12-08. (The individual MSigDB gene-set page of `KEGG_MEDICUS_REFERENCE_GLYCOLYSIS`,
  read the same day, shows the generic CC BY 4.0 notice instead; this file follows the licence
  terms page, which is the more specific and the more demanding statement.)
- **What was changed:** as in section 1, items 3 to 5. **The `kegg` rows of both tables,
  including the mouse ortholog mapping, are a derived work of the KEGG MEDICUS gene sets and are
  offered under the same licence, CC BY-SA 4.0.**

## 3. Excluded: KEGG legacy and BioCarta gene sets

The image contains **no KEGG legacy and no BioCarta content**. The subcollections
`CP:KEGG_LEGACY` (sets named `KEGG_*` without `MEDICUS`) and `CP:BIOCARTA` (sets named
`BIOCARTA_*`) were removed at build time, because the MSigDB licence terms
(<https://www.gsea-msigdb.org/gsea/msigdb_license_terms.jsp>, read 2026-12-08) list both under
further restrictions:

- KEGG legacy sets: © 1995-2017 Kanehisa Laboratories, provided to the Broad Institute "with
  qualified permission", subject to KEGG's own academic and commercial licensing policies.
- BioCarta sets: © 2000-2017 BioCarta, provided "with qualified permission", conditioned on
  retaining the copyright notice and agreeing to BioCarta's disclaimer (the same notice appears
  on the MSigDB gene-set page of `BIOCARTA_P53_PATHWAY`, read 2026-12-08).

The build fails if any set of either remains (checked on subcollection codes and on set-name
prefixes). The number of sets removed is recorded in `msigdb/MANIFEST.json`
(`stripped_subcollections`). The AAAS/STKE Cell Signaling sets (`ST_` prefix), the third group
the licence page names, "have been removed in MSigDB version v7.0 and above" and do not occur in
2026.1.

## 4. Other sources inside the bundled MSigDB collections

MSigDB compiles its canonical-pathway and ontology collections from other resources. They are
redistributed here as part of MSigDB 2026.1 under the MSigDB terms of section 1. The MSigDB
licence terms list no further restriction for any of them. MSigDB describes the sources on
<https://www.gsea-msigdb.org/gsea/msigdb/human/collection_details.jsp> (read 2026-12-08). The
providers' own terms, where they could be read:

- **Gene Ontology** (C5 `GO:BP`, `GO:MF`, `GO:CC`; keys `go_bp`, `go_mf`, `go_cc`):
  <https://geneontology.org/>. Licence, from <https://geneontology.org/docs/go-citation-policy/>
  (read 2026-12-08): "Gene Ontology Consortium data and data products are licensed under the
  Creative Commons Attribution 4.0 Unported License" (CC BY 4.0,
  <https://creativecommons.org/licenses/by/4.0/>); copyright © 1999–2026 Gene Ontology
  Consortium. The policy asks that users mention the GO release; the GO release that MSigDB
  2026.1 used could not be determined (the MSigDB release notes could not be read). Citations
  given by the GO Consortium: Ashburner et al., "Gene ontology: tool for the unification of
  biology", *Nat Genet* 2000, doi:10.1038/75556; The Gene Ontology Consortium, "The Gene Ontology
  knowledgebase in 2026", *Nucleic Acids Res* 2025, doi:10.1093/nar/gkaf1292. The GO data are
  provided as is, without warranty of any kind (GO policy page).
- **Reactome** (C2 `CP:REACTOME`; key `reactome`): <https://reactome.org/>. Licence, from
  <https://reactome.org/license> (read 2026-12-08): "All data in the Reactome database and files
  derived from that data" are under the Creative Commons Public Domain Dedication (CC0 1.0,
  <https://creativecommons.org/publicdomain/zero/1.0/>); "Attribution is encouraged but not
  required." (Reactome's pathway illustrations, icons and art are CC BY 4.0; none are bundled.)
  MSigDB filtered the Reactome sets to remove inter-set redundancy; for citation MSigDB points to
  <http://www.reactome.org/cite>.
- **WikiPathways** (C2 `CP:WIKIPATHWAYS`; key `c2`): <https://www.wikipathways.org/>. Licence,
  from <https://www.wikipathways.org/terms.html> (read 2026-12-08): "WikiPathways content is
  covered by the Creative Commons CC0 Waiver" (CC0 1.0); WikiPathways asks, as a non-binding
  expectation, for citation or attribution with a link to that page. For citation MSigDB points
  to <https://www.wikipathways.org/cite.html>.
- **Pathway Interaction Database (PID)** (C2 `CP:PID`; key `c2`): MSigDB names the source as "The
  National Cancer Institute (NCI) Pathway Interaction Database (PID)", now available via NDEx;
  the MSigDB gene-set page of `PID_P53_DOWNSTREAM_PATHWAY` (read 2026-12-08) shows
  "Contributed by: Pathway Interaction Database (NCI, NIH and Nature Publishing Group)", source
  publication PubMed 18832364 (Schaefer CF et al.), and the CC BY 4.0 notice of MSigDB. **The
  provider's own terms could not be read:** <https://pid.nci.nih.gov/> no longer resolves
  (checked 2026-12-08) and no current NCI or NDEx licence statement for PID was found. This file
  therefore names no PID licence beyond the MSigDB terms.
- **C2 `CP`** (key `c2`): canonical pathways without a subcollection of their own in MSigDB
  2026.1: 10 sets with the prefix `SA_` (MSigDB gene-set page of `SA_B_CELL_RECEPTOR_COMPLEXES`:
  "Contributed by: SigmaAldrich"), 8 sets with the prefix `SIG_` (page of `SIG_CD40PATHWAYMAP`:
  "Contributed by: Signaling Gateway"; MSigDB: "The Signaling Gateway is hosted by the San Diego
  Supercomputer Center at University of California, San Diego") and the set `WNT_SIGNALING`
  (page: "Contributed by: SuperArray", exact source `PAHS-043A`). All three pages (read
  2026-12-08) show the MSigDB CC BY 4.0 notice and no further restriction. MSigDB gives only
  links for SigmaAldrich and SuperArray SABiosciences; their own terms were not found and no
  licence is named for them here beyond the MSigDB terms.
- **C2 `CGP`** (key `c2`): chemical and genetic perturbation signatures curated by MSigDB from
  the literature; each set's MSigDB page cites its publication. Covered by the MSigDB terms of
  section 1; no separate provider terms apply.

## 5. msigdbr and babelgene (software used to build the tables)

- **msigdbr 26.1.1** (R package, conda-forge `r-msigdbr`), Igor Dolgalev,
  <https://igordot.github.io/msigdbr/>. Licence: MIT (package `DESCRIPTION`: "MIT + file
  LICENSE"), read from the installed package on 2026-12-08. Used to read MSigDB and to map the
  human sets to mouse.
- **babelgene 22.9** (R package, conda-forge `r-babelgene`), Igor Dolgalev. Licence: MIT
  (package `DESCRIPTION`: "MIT + file LICENSE"), read from the installed package on 2026-12-08.
  Its ortholog table is compiled, as its `DESCRIPTION` states, from the HGNC Comparison of
  Orthology Predictions (HCOP).

## 6. STRING v12.0

- **Source:** STRING v12.0 download files for *Homo sapiens* (taxon 9606) and *Mus musculus*
  (taxon 10090): `protein.links.v12.0`, `protein.info.v12.0` and `protein.aliases.v12.0`, from
  <https://stringdb-downloads.org/download/>. URLs and sha256 checksums are in
  `string/MANIFEST.json`. Project page: <https://string-db.org/>.
- **Licence:** Creative Commons Attribution 4.0 International (CC BY 4.0),
  <https://creativecommons.org/licenses/by/4.0/>. From <https://string-db.org/cgi/access>
  (read 2026-12-08): the data are "freely available under the Creative Commons Attribution 4.0
  (CC BY 4.0) license"; "When using the data, please credit STRING and indicate any changes or
  additions you made to the data"; "Derived files, such as indexes, may also be redistributed
  given clear attribution to STRING"; "Material from other resources that STRING incorporates or
  displays remains subject to the terms of its original provider."
- **Copyright:** "© STRING Consortium 2026" (footer of <https://string-db.org/cgi/about>, read
  2026-12-08). The same page names the Swiss Institute of Bioinformatics, the Novo Nordisk
  Foundation Center for Protein Research, the University of Zurich and EMBL Heidelberg.
- **Citation** (STRING references page, read 2026-12-08): Szklarczyk D, Kirsch R, Koutrouli M,
  Nastou K, Mehryary F, Hachilif R, Gable AL, Fang T, Doncheva NT, Pyysalo S, Bork P, Jensen LJ,
  von Mering C. The STRING database in 2023: protein-protein association networks and functional
  enrichment analyses for any sequenced genome of interest. *Nucleic Acids Res.*
  2023;51(D1):D638-D646. PubMed 36370105.
- **What was changed:**
  1. Only the combined score was kept; edges with a combined score below 400 were removed.
  2. Proteins were mapped to Ensembl gene IDs through the `Ensembl_gene` rows of the aliases
     file; edges with an unmapped end were removed; protein pairs were collapsed to gene pairs
     (highest score kept), written once per undirected pair, without self pairs.
  3. The node table keeps the STRING protein ID, its Ensembl gene and STRING's preferred name.
  4. The data were reformatted into tab-separated `edges.tsv.gz` and `nodes.tsv.gz` per species.
