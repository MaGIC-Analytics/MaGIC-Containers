# Attribution: reference data bundled in magic-py-sc-core

Installed at `/opt/magic/data/ATTRIBUTION.md`, beside `MANIFEST.json`, which lists every file
under `/opt/magic/data/` with its sha256 and size, and every source URL with the sha256 and
size the build verified.

The MaGIC code in this repository is MIT-licensed. The third-party software packages in this
image and the data below keep their upstream licences; nothing here relicenses them.

Every item below is under a permissive licence (CC BY 4.0, CC0 1.0 or MIT). This image holds no
CellTypist model and no reference atlas.

## 1. Cell Ontology (CL), release 2025-10-16

- **Source:** <http://purl.obolibrary.org/obo/cl/releases/2025-10-16/cl-basic.obo>
  (`data-version: cl/releases/2025-10-16/cl-basic.owl`), 2,907,656 bytes, sha256
  `2ee904c728ff736dadc71ef23e6ea90efb16a2ff4dcc10bc085ff65fb4d5adb3`.
  Project: <https://obophenotype.github.io/cell-ontology/>.
- **Licence:** Creative Commons Attribution 4.0 International (CC BY 4.0),
  <https://creativecommons.org/licenses/by/4.0/>. The OBO Foundry entry states "License CC BY
  4.0" (<https://obofoundry.org/ontology/cl.html>), and the repository's `LICENSE` file is the
  "Attribution 4.0 International" text
  (<https://raw.githubusercontent.com/obophenotype/cell-ontology/master/LICENSE>).
- **Citations:** Tan SZK, Puig-Barbe A, Goutte-Gattat D, et al. The Cell Ontology in the age of
  single-cell omics. Sci Data 2026;13:946. <https://doi.org/10.1038/s41597-026-07173-8> (the
  citation the CL repository's README asks for). Diehl AD, Meehan TF, Bradford YM, et al. The
  Cell Ontology 2016: enhanced content, modularization, and ontology interoperability. J Biomed
  Semantics 2016;7:44. <https://doi.org/10.1186/s13326-016-0088-7> (the publication the OBO
  Foundry entry lists).
- **Bundled:** `cell_ontology/cl-basic.obo`, unchanged.
- **Changes:** none to the file. Term names from it fill the `cl_name` column of
  `cell_ontology/cl_mapping.tsv.gz` (section 2).

## 2. Human Reference Atlas crosswalks of annotation tools to the Cell Ontology

- **Sources** (Human Reference Atlas, HuBMAP; each maps to CL release 2025-10-16):

  | Crosswalk | URL | Bytes | sha256 |
  |---|---|---|---|
  | CellTypist v1.4 | <https://cdn.humanatlas.io/digital-objects/ctann/celltypist/v1.4/assets/celltypist-crosswalk.csv> | 98,797 | `45c838d2883fdf9563918cc3882b06ff80a07906a60ff829c6b87dfa3baff492` |
  | Azimuth v1.4 | <https://cdn.humanatlas.io/digital-objects/ctann/azimuth/v1.4/assets/azimuth-crosswalk.csv> | 112,055 | `e784be3db2826fafbe02782f55670172229406eb7c3fcf04c0fc3d0d881db342` |
  | Pan-human Azimuth v1.3 | <https://cdn.humanatlas.io/digital-objects/ctann/pan-human-azimuth/v1.3/assets/pan-human-azimuth-crosswalk.csv> | 51,617 | `0f8171145aa0cbad35f10ce6200ff681dc4aa8f21304c61d03edbdc0fbed1b4e` |
  | popV v1.5 | <https://cdn.humanatlas.io/digital-objects/ctann/popv/v1.5/assets/popv-crosswalk.csv> | 48,964 | `dfdcb565f29b5d16698e9269a9b29b48f5e541081210cffc0f68d36c5ebaee38` |

- **Licence:** CC BY 4.0. Each crosswalk's `metadata.json` (same folder as `assets/`) states
  `"license": "Creative Commons Attribution 4.0 International ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/))"`.
- **Citations:**
  - Quardokus EM, Puig-Barbe A. 2026. Crosswalk of CellTypist Annotated Cells to Cell Ontology,
    v1.4. <https://doi.org/10.48539/HBM799.WSHD.289>.
  - Quardokus EM. 2026. Crosswalk of Azimuth Annotated Cells to Cell Ontology, v1.4.
    <https://doi.org/10.48539/HBM469.SKDL.348>.
  - Puig-Barbe A. 2026. Crosswalk of Pan-Human Azimuth Annotated Cells to Cell Ontology, v1.3.
    <https://doi.org/10.48539/HBM923.NBSN.553>.
  - Quardokus EM, Puig-Barbe A. 2026. Crosswalk of Popular Vote (popV) Annotated Cells to Cell
    Ontology, v1.5. <https://doi.org/10.48539/HBM674.ZGMJ.643>.
- **Bundled:** the four CSV files unchanged under `cell_ontology/hra_crosswalks/`, and the
  derived table `cell_ontology/cl_mapping.tsv.gz`.
- **Changes (derived table):** the data rows of the four crosswalks (metadata lines above the
  header dropped) merged into one table with a `tool` column; the CL term name from the bundled
  CL release added (`cl_name`), with a status of the CL ID in that release (`cl_status`) and the
  number of distinct CL IDs a label has within its tool (`label_cl_ids`); columns renamed; rows
  sorted. No row is dropped or edited. The rules are in README.md ("Bundled data").

## 3. Cell-cycle gene lists (Seurat `cc.genes.updated.2019`)

- **Source:** Seurat R package, `data/cc.genes.updated.2019.rda` at commit
  `2fee3a4edca6406110483bf0cbb8acc193b32584` (Seurat 6.0.1.9001; the file was last changed in
  commit `d28233a843ede385acdee1cae7e9fb9d70e76078`, 2019-09-13),
  <https://raw.githubusercontent.com/satijalab/seurat/2fee3a4edca6406110483bf0cbb8acc193b32584/data/cc.genes.updated.2019.rda>,
  538 bytes, sha256 `ffd7a3644f3137098d0d4b35c5ff654d70377a3ceab597b8159b0b9d16d84edf`.
  The lists are the updated (2019) symbols of the S-phase and G2/M genes of Tirosh I, Izar B,
  Prakadan SM, et al. Dissecting the multicellular ecosystem of metastatic melanoma by
  single-cell RNA-seq. Science 2016;352(6282):189-196. <https://doi.org/10.1126/science.aad0501>.
- **Licence:** MIT. Seurat's `DESCRIPTION` at that commit: "License: MIT + file LICENSE"; its
  `LICENSE` file (<https://raw.githubusercontent.com/satijalab/seurat/2fee3a4edca6406110483bf0cbb8acc193b32584/LICENSE>)
  reads "YEAR: 2021", "COPYRIGHT HOLDER: Seurat authors", "SPDX-License-Identifier: MIT". The
  MIT License text (SPDX `MIT`), completed with those values:

  > MIT License
  >
  > Copyright (c) 2021 Seurat authors
  >
  > Permission is hereby granted, free of charge, to any person obtaining a copy of this software
  > and associated documentation files (the "Software"), to deal in the Software without
  > restriction, including without limitation the rights to use, copy, modify, merge, publish,
  > distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
  > Software is furnished to do so, subject to the following conditions:
  >
  > The above copyright notice and this permission notice shall be included in all copies or
  > substantial portions of the Software.
  >
  > THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING
  > BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
  > NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
  > DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
  > OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
- **Bundled:** `cell_cycle/cell_cycle_genes.tsv` (the `.rda` file itself is not kept).
- **Changes:** the two R character vectors exported to text (`species`, `phase`, `gene`,
  `human_gene`); mouse rows added as HCOP orthologues of the human genes (section 4; rule in
  README.md, "Bundled data").

## 4. HGNC Comparison of Orthology Predictions (HCOP), human to mouse

- **Source:** <https://storage.googleapis.com/public-download-files/hcop/human_mouse_hcop_fifteen_column.txt.gz>
  (file dated 2026-10-01; HGNC replaces this file in place and keeps no archived copy of it, so
  the build pins it by checksum),
  3,454,647 bytes, sha256 `0cfb78e4eb273751e0557e8230445a60e844bfaf958e32740d4a266fb41cdb35`.
- **Licence:** CC0 1.0. HGNC: "all data is released under the Creative Commons Public Domain
  (CC0) License. This means that any form of reuse of the content is permitted."
  (<https://www.genenames.org/about/license/>). HGNC asks users to reference the "HUGO Gene
  Nomenclature Committee at the University of Cambridge" and the website URL,
  <https://www.genenames.org/>.
- **Citation:** Yates B, Gray KA, Jones TEM, Bruford EA. Updates to HCOP: the HGNC comparison of
  orthology predictions tool. Briefings in Bioinformatics 2021;22(6):bbab155.
- **Bundled:** `orthologues/human_mouse_hcop_fifteen_column.txt.gz`, unchanged.
- **Changes:** none.
