# Attribution: reference data in magic-py-sc-downstream

Installed at `/opt/magic/data/ATTRIBUTION.md`, beside `MANIFEST.json`, which lists every file
under `/opt/magic/data/` with its sha256 and size, and every source URL with the sha256 and
size the build verified.

The MaGIC code in this repository is MIT-licensed. The third-party software packages in this
image and the data below keep their upstream licences; nothing here relicenses them.

Sections 1 to 5 are the data bundled under `/opt/magic/data/`, each under a permissive licence
(Apache 2.0, CC BY 4.0 or CC0 1.0). Sections 6 and 7 are data files that two software packages
install with themselves, left exactly as the packages install them. The LIANA+ resource file
(section 7) contains resources under non-commercial licences; they are named there.

## 1. PROGENy pathway models (human and mouse)

- **Source:** the PROGENy R package (saezlab/progeny at commit `9a19a3b641ef4c1c8dd9cb7959bd71d4dcf8c908`, package version 1.17.3;
  both files were last changed in commit `c10e270121fb01b5cec6c078013f8991d66efba5`, 2020-01-17),
  full models:

  | File | URL | Bytes | sha256 |
  |---|---|---|---|
  | `model_human_full.rda` | <https://raw.githubusercontent.com/saezlab/progeny/9a19a3b641ef4c1c8dd9cb7959bd71d4dcf8c908/data/model_human_full.rda> | 4,338,248 | `3094f1fa1bb5395c1074280402c0e30ef47ba9ec36f4829ca3e539d019255ee5` |
  | `model_mouse_full.rda` | <https://raw.githubusercontent.com/saezlab/progeny/9a19a3b641ef4c1c8dd9cb7959bd71d4dcf8c908/data/model_mouse_full.rda> | 3,124,792 | `574f0c4f0668e8f8d1bb44b7690dbd4b4b5771f53a323f9397f8059faf7ce797` |

  The mouse model is PROGENy's own, made by transforming the human genes to their mouse
  orthologues (package README).
- **Licence:** Apache License 2.0. Package `DESCRIPTION` at that commit: "License: Apache License
  (== 2.0) | file LICENSE". The package's `LICENSE` file
  (<https://raw.githubusercontent.com/saezlab/progeny/9a19a3b641ef4c1c8dd9cb7959bd71d4dcf8c908/LICENSE>) is the Apache License 2.0
  text, byte-identical (sha256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`)
  to the copy installed beside the tables, `progeny/LICENSE-Apache-2.0.txt`.
- **Citation:** Schubert M, Klinger B, Klünemann M, Sieber A, et al. Perturbation-response genes
  reveal signaling footprints in cancer gene expression. Nat Commun 2018;9(1):20.
  <https://doi.org/10.1038/s41467-017-02391-6>.
- **Bundled:** `progeny/progeny_human.tsv.gz`, `progeny/progeny_mouse.tsv.gz` (the `.rda` files
  are not kept).
- **Changes:** the R data frames (`gene`, `pathway`, `weight`, `p.value`) exported to text with
  columns renamed to `source` (pathway), `target` (gene), `weight`, `padj` (p.value); rows
  sorted. Every gene of every pathway is kept; nothing is filtered (README.md, "Bundled data").

## 2. CollecTRI regulons

- **Source:** <https://zenodo.org/records/8192729/files/CollecTRI_regulons.csv?download=1>
  (Zenodo record 8192729, version 2.0), 4,345,649 bytes, sha256
  `4473c9189dd53dacc80297709ad1452dda1086a1cc2185f9a56146c261668701`.
- **Licence:** CC BY 4.0, <https://creativecommons.org/licenses/by/4.0/> (the Zenodo record's
  licence, `cc-by-4.0`). The CollecTRI README: "The CollecTRI-derived regulons are freely
  available. The original licenses of all resources included in CollecTRI can be found
  [here](https://github.com/saezlab/pypath/blob/master/pypath/resources/data/resources.json)".
  The constituent resources and their licences as OmniPath records them:
  - CC BY 4.0: ExTRI, GOA, IntAct, SIGNOR, CytReg, TFactS, Pavlidis2021, NTNU Curated;
  - CC BY-SA 4.0: TRRUST ("TRRUST network data are freely available for both academic and
    commercial use under the Creative Commons Attribution-ShareAlike 4.0 International (CC
    BY-SA 4.0) license.");
  - LGPL-3.0: HTRIdb;
  - Academic Free License 3.0: GEREDB;
  - DoRothEA (confidence level A), with an informal statement: "DoRothEA is intended only for
    academic use as in contains resources whose licenses don't permit commercial use."
- **Citation:** Müller-Dott S, Tsirvouli E, Vazquez M, Ramirez Flores RO, et al. Expanding the coverage of
  regulons from high-confidence prior knowledge for accurate estimation of transcription factor
  activities. Nucleic Acids Res 2023;51(20):10934-10949. <https://doi.org/10.1093/nar/gkad841>.
- **Bundled:** `collectri/CollecTRI_regulons.csv`, unchanged (human gene symbols).
- **Changes:** none.

## 3. MSigDB hallmark gene sets, release 2026.1 (H, human; MH, mouse)

- **Source:** Molecular Signatures Database (MSigDB) release 2026.1, as packaged for the R
  package msigdbr: <https://zenodo.org/records/18968178/files/msigdb.2026.1.zip?download=1>,
  44,335,790 bytes, md5 `512ba99c6827141a9d471972b812d4ac`, sha256
  `84c8ff3270db946ced2a7a4beacf866a3d4ce138af2cbdb1dae76eacb4d4c576`. Project page:
  <https://www.gsea-msigdb.org/gsea/msigdb/>.
- **Licence:** Creative Commons Attribution 4.0 International (CC BY 4.0). The MSigDB licence
  terms (<https://www.gsea-msigdb.org/gsea/msigdb_license_terms.jsp>) apply it to "MSigDB
  versions v6.0 to v7.5.1, and v2022.1 and above" and add that "Some MSigDB gene sets are
  distributed with further restrictions"; the sets they name (KEGG, BioCarta, AAAS/STKE) are not
  hallmark sets, and none of them is in this image.
- **Copyright:** © Broad Institute, Inc., Massachusetts Institute of Technology, and Regents of
  the University of California.
- **Citations:**
  - Subramanian A, Tamayo P, Mootha VK, et al. Gene set enrichment analysis: a knowledge-based
    approach for interpreting genome-wide expression profiles. Proc Natl Acad Sci USA
    2005;102(43):15545-15550. <https://doi.org/10.1073/pnas.0506580102>.
  - Liberzon A, Birger C, Thorvaldsdóttir H, Ghandi M, Mesirov JP, Tamayo P. The Molecular
    Signatures Database Hallmark Gene Set Collection. Cell Systems 2015;1(6):417-425.
    <https://doi.org/10.1016/j.cels.2015.12.004>.
  - For the mouse sets: Castanza AS, Recla JM, Eby D, Thorvaldsdóttir H, Bult CJ, Mesirov JP.
    Extending support for mouse data in the Molecular Signatures Database (MSigDB). Nat Methods
    2023;20(11):1619-1620. <https://doi.org/10.1038/s41592-023-02014-7>.
- **Bundled:** `msigdb/msigdb_hallmark_human.tsv.gz` (collection H, 50 sets) and
  `msigdb/msigdb_hallmark_mouse.tsv.gz` (collection MH of Mouse MSigDB, 50 sets).
- **Changes:** only the members `msigdb.2026.1.Hs.H.rds` and `msigdb.2026.1.Mm.MH.rds` of the
  archive are read; nothing else from it is written, and the archive itself is in no layer of
  the image. Each table keeps the columns `gs_name`, `gs_id`, `gene_symbol` (`db_gene_symbol`),
  `ncbi_gene`, `ensembl_gene`; rows sorted.

## 4. AIRR Community germline reference sets (OGRDB), human and mouse

- **Source:** the Open Germline Receptor Database, <https://ogrdb.airr-community.org/>. Human
  sets from their versioned Zenodo records: IGH_VDJ revision 10
  (<https://doi.org/10.5281/zenodo.20409587>), IGKappa_VJ revision 5
  (<https://doi.org/10.5281/zenodo.20409594>), IGLambda_VJ revision 4
  (<https://doi.org/10.5281/zenodo.20409602>), IGHC revision 1
  (<https://doi.org/10.5281/zenodo.18172018>). Mouse sets from the OGRDB API: every set the
  index <https://ogrdb.airr-community.org/api_v2/germline/sets/10090> lists (45 sets), each at
  its latest release (the revision is in the file name). Files and checksums: table below.
- **Licence:** CC0 1.0. "Information provided on this site is published under a CC0 (Creative
  Commons 0) license." (<https://ogrdb.airr-community.org/render_page/licensing_statement.html>).
  Each set's Zenodo record carries a `licence.txt` that begins "This material is released under
  Creative Commons CC0 1.0 licence"; it is bundled as `ogrdb/licence.txt`.
- **Citations:** Lees W, Peres A, Klein K, Amos et al. OGRDB and VDJbase, Nucleic Acids
  Research, 2025. For the human sets also: Collins AM, et al. Front Immunol 2024,
  <https://doi.org/10.3389/fimmu.2023.1330153>.
- **Bundled:** `ogrdb/human/*.fasta` and `ogrdb/mouse/*.fasta` (IMGT-gapped and ungapped
  FASTA, unchanged; for human IGHC only the ungapped file, which is identical to the gapped one)
  and `ogrdb/licence.txt`.
- **Changes:** none. No IgBLAST database is built from them in the image.

### What the sets cover, and what that means for Dandelion

The sets cover **immunoglobulin (B-cell receptor) loci only**:

| | Human | Mouse |
|---|---|---|
| IGH | V, D, J (IGH_VDJ) and constant regions (IGHC: IGHA, IGHD, IGHE, IGHG, IGHM) | V, D, J for 7 strains (C57BL/6, BALB/c, CAST/EiJ, LEWES/EiJ, MSM/MsJ, NOD/ShiLtJ, PWD/PhJ); no constant regions |
| IGK | V, J; no constant region | V for 19 strains, J for all strains; no constant region |
| IGL | V, J; no constant region | V for 19 strains, J for all strains; no constant region |
| TRA, TRB, TRG, TRD | **none** | **none** |

OGRDB publishes no T-cell receptor set for any species. Without the IMGT reference sets (which
are not bundled, and are staged separately where a site uses them), Dandelion with
`db="ogrdb"` can therefore re-annotate and reconstruct germlines only for **B-cell receptor**
contigs (human; mouse for the strains above, with heavy and light chains together only for the
7 strains that have an IGH set), and can assign the **heavy-chain isotype for human only**. It
cannot annotate **T-cell receptor** contigs of either species, light-chain constant genes, or
mouse isotypes. Dandelion also expects an IgBLAST database folder in its own layout; building
it from these FASTA files is a run-time step, not part of the image.

### Files

| File (under `/opt/magic/data/`) | Bytes | sha256 | Source |
|---|---|---|---|
| `ogrdb/licence.txt` | 6,448 | `f7a1011168dfd12098da2b88c54f22b2791458b2011d3ceae3b3f16c2b3340a5` | <https://zenodo.org/api/records/20409587/files/licence.txt/content> |
| `ogrdb/human/Homo_sapiens_IGH_VDJ_rev_10_gapped.fasta` | 72,614 | `681db69932757bd09253cbef990a64959f8c8745e46f364bcb35963ea4f16a65` | <https://zenodo.org/api/records/20409587/files/Homo_sapiens_IGH_VDJ_rev_10_gapped.fasta/content> |
| `ogrdb/human/Homo_sapiens_IGH_VDJ_rev_10_ungapped.fasta` | 67,484 | `bd3266ed3e9cdb1ff93d993ad0a1eddb5e95e6af8d7ce8710cf4a778ebbcaf55` | <https://zenodo.org/api/records/20409587/files/Homo_sapiens_IGH_VDJ_rev_10_ungapped.fasta/content> |
| `ogrdb/human/Homo_sapiens_IGKappa_VJ_rev_5_gapped.fasta` | 29,388 | `592ed2724a9f6c92d1f1c75ad900fd9de4389b6d8d5f32049f865613729a943f` | <https://zenodo.org/api/records/20409594/files/Homo_sapiens_IGKappa_VJ_rev_5_gapped.fasta/content> |
| `ogrdb/human/Homo_sapiens_IGKappa_VJ_rev_5_ungapped.fasta` | 25,768 | `30a81704fa7614d8f1b758f3a28ac5f86b5ed890a8fd0ac5887fad21904e4ffd` | <https://zenodo.org/api/records/20409594/files/Homo_sapiens_IGKappa_VJ_rev_5_ungapped.fasta/content> |
| `ogrdb/human/Homo_sapiens_IGLambda_VJ_rev_4_ungapped.fasta` | 28,289 | `178a6bd79a2f1777eac96a103c4eeaaa6834eee781e84755dd1d597ba626858f` | <https://zenodo.org/api/records/20409602/files/Homo_sapiens_IGLambda_VJ_rev_4_ungapped.fasta/content> |
| `ogrdb/human/Homo_sapiens_IGLambda_VJ_rev_4_gapped.fasta` | 32,012 | `28533d72a46f343c95fc04a30a823a74b2591ab570fd185f57b73cce4f6deb1a` | <https://zenodo.org/api/records/20409602/files/Homo_sapiens_IGLambda_VJ_rev_4_gapped.fasta/content> |
| `ogrdb/human/Homo_sapiens_IGHC_rev_1_ungapped.fasta` | 410,064 | `6d6da3353f18be98012a777f6f0aab2160842f8a0a517563bded190d6324f772` | <https://zenodo.org/api/records/18172018/files/Homo_sapiens_IGHC_rev_1_ungapped.fasta/content> |
| `ogrdb/mouse/Mus_musculus_AKR_J_IGLV_rev_1_gapped.fasta` | 1,084 | `39b08f18d06ca6bce2453b6efe4cd0e41831457c8898aaae951bc3ba125b2b56` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.AKR.sl.J%20IGLV.AKR.sl.J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_AKR_J_IGLV_rev_1_ungapped.fasta` | 962 | `6400d502e7004be1c081a51bfce157155b701374ed16c3735aacd9eb5e06a356` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.AKR.sl.J%20IGLV.AKR.sl.J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_C3H_HeJ_IGLV_rev_1_gapped.fasta` | 1,084 | `58fa7cde3c046da459da8c3da47615751826549eaba43f549c601724494d09d6` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C3H.sl.HeJ%20IGLV.C3H.sl.HeJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_C3H_HeJ_IGLV_rev_1_ungapped.fasta` | 962 | `78672fc6e086680fd3050cd263e9fc872c4891cd9ec79d339093a6f02894aebd` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C3H.sl.HeJ%20IGLV.C3H.sl.HeJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_C57BL_6J_IGLV_rev_1_gapped.fasta` | 1,084 | `487a1b335ffd369335059816a8b3d48b7eb01aefb6fcd618c8a223ebd8677e0a` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C57BL.sl.6J%20IGLV.C57BL.sl.6J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_C57BL_6J_IGLV_rev_1_ungapped.fasta` | 962 | `60dadb4acb80201ee3a4986c9bddf87f8adeda1c0b90e77820591e0ba9d7df50` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C57BL.sl.6J%20IGLV.C57BL.sl.6J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_CBA_J_IGLV_rev_1_gapped.fasta` | 1,084 | `f20c451c89b607831f5639675bb1b7a2c86f3e496129e124b6184537a3f9aeb2` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CBA.sl.J%20IGLV.CBA.sl.J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_CBA_J_IGLV_rev_1_ungapped.fasta` | 962 | `a5278b76186676b8bc38a79afb6cf5b539071b27bcec873453fde04690d14564` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CBA.sl.J%20IGLV.CBA.sl.J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_DBA_1J_IGLV_rev_1_gapped.fasta` | 1,084 | `7594146173c8ab89bfee6ec5820f85fa2b9e1b0c5a2f7857a075b5db76e4ce23` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.1J%20IGLV.DBA.sl.1J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_DBA_1J_IGLV_rev_1_ungapped.fasta` | 962 | `2d98240328b2947dea779b5473f81543d30be340dce7fa6e5f2ede03c96bbdbb` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.1J%20IGLV.DBA.sl.1J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_DBA_2J_IGLV_rev_1_gapped.fasta` | 1,084 | `5199b4ad57b95397507e247ea42a9ef86367fecfc3be50bc3b28bf90ff763ca0` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.2J%20IGLV.DBA.sl.2J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_DBA_2J_IGLV_rev_1_ungapped.fasta` | 962 | `f77023b46704eab1ae918ee8a3454ee651b58673f821dec93135d3f65451e447` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.2J%20IGLV.DBA.sl.2J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_LEWES_EiJ_IGLV_rev_1_gapped.fasta` | 1,441 | `faea95b476550461d5f91c56f410f8187bf3eb3c77c28ae32e1f23d1e29e5561` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.LEWES.sl.EiJ%20IGLV.LEWES.sl.EiJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_LEWES_EiJ_IGLV_rev_1_ungapped.fasta` | 1,276 | `ffeb0544d97a9ab7680e027d05e46d659d936d9c2f15d69335e9f6b0f1531200` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.LEWES.sl.EiJ%20IGLV.LEWES.sl.EiJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_MRL_MpJ_IGLV_rev_1_gapped.fasta` | 1,084 | `9e2254442113e325c386e6e106eac9f6a4942873b19e96f90b276a252d23be6d` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MRL.sl.MpJ%20IGLV.MRL.sl.MpJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_MRL_MpJ_IGLV_rev_1_ungapped.fasta` | 962 | `e61ac04f44aa2dcc2f4e1afe4e1e8846f41394880d5f66e7d31d561244590511` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MRL.sl.MpJ%20IGLV.MRL.sl.MpJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_NOD_ShiLtJ_IGLV_rev_1_gapped.fasta` | 1,084 | `388688241ce27ead10f7be4f019c33a62ba0065aa685e4f6058a9188ea1cd736` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOD.sl.ShiLtJ%20IGLV.NOD.sl.ShiLtJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_NOD_ShiLtJ_IGLV_rev_1_ungapped.fasta` | 962 | `78afdb2a990ea60847e1c05f57de91e4a9f7f37d71229804e51de7e58b64689b` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOD.sl.ShiLtJ%20IGLV.NOD.sl.ShiLtJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_NOR_LtJ_IGLV_rev_1_gapped.fasta` | 1,084 | `baf9a6fad4147c4a0e0349b51912b776b002f7e7143e3ac549e803d79407d799` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOR.sl.LtJ%20IGLV.NOR.sl.LtJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_NOR_LtJ_IGLV_rev_1_ungapped.fasta` | 962 | `92b6232ae3caa6eb35b0a1063281cb52b7c73f4d9bf5b057beb83e28f7316c94` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOR.sl.LtJ%20IGLV.NOR.sl.LtJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_NZB_BlNJ_IGLV_rev_1_gapped.fasta` | 1,084 | `f987863811753693c5dc9a13c7f55bd7fc71ed90b1f519ecf41546f2f08cbf54` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NZB.sl.BlNJ%20IGLV.NZB.sl.BlNJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_NZB_BlNJ_IGLV_rev_1_ungapped.fasta` | 962 | `26a1480e54403b96f4bc0002cc3b67a8c4e37a3a05c418a3392a48d334d6040c` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NZB.sl.BlNJ%20IGLV.NZB.sl.BlNJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_PWD_PhJ_IGLV_rev_1_gapped.fasta` | 1,084 | `bae9b639ee3fbcb1353ba7dc2ea902c4de0774b9953a16a0db4c4690835e6049` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.PWD.sl.PhJ%20IGLV.PWD.sl.PhJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_PWD_PhJ_IGLV_rev_1_ungapped.fasta` | 962 | `87d8f3aa0c4c37992bf7fd9796795506515f04d2ea6119bc7643a4b93fc065c4` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.PWD.sl.PhJ%20IGLV.PWD.sl.PhJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_SJL_J_IGLV_rev_1_gapped.fasta` | 1,084 | `76c9f2aa40286f14c1a022ca157590fb73d9b2d7c080a7e81ef1967679cc0665` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.SJL.sl.J%20IGLV.SJL.sl.J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_SJL_J_IGLV_rev_1_ungapped.fasta` | 962 | `15d21fe58616ef87ad1719cfa5b0c96c5520e5b7198b56868d3e594058555276` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.SJL.sl.J%20IGLV.SJL.sl.J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_AKR_J_IGKV_rev_1_gapped.fasta` | 30,271 | `db8518d0808f50899579dbd497617c17bf6a78f5d388faa0f5116a211b311917` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.AKR.sl.J%20IGKV.AKR.sl.J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_AKR_J_IGKV_rev_1_ungapped.fasta` | 26,589 | `bb5eb618b8bd580b8d52d591e6b4452c6bbb6f19727b18544021c9a40932d98e` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.AKR.sl.J%20IGKV.AKR.sl.J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_BALB_c_ByJ_IGKV_rev_1_gapped.fasta` | 34,920 | `9ea793dd451f818ad2880963e51df723407395bb8e5ceb0fbdf68a9d58a30eb7` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.BALB.sl.c.sl.ByJ%20IGKV.BALB.sl.c.sl.ByJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_BALB_c_ByJ_IGKV_rev_1_ungapped.fasta` | 30,582 | `0a91b258f7256a9b9bff8300ff5cd1cf85e2367331b1e94edcfe4bbe1ed76b9d` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.BALB.sl.c.sl.ByJ%20IGKV.BALB.sl.c.sl.ByJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_C3H_HeJ_IGKV_rev_1_gapped.fasta` | 34,208 | `43760231f9a436d23cc0bb54caed26e7af1de137db651db9e2f027ca440782ab` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C3H.sl.HeJ%20IGKV.C3H.sl.HeJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_C3H_HeJ_IGKV_rev_1_ungapped.fasta` | 29,931 | `58f63668b2f237f54ad6ea87eeb455df639a046f0fb150adc50c83675742f1c1` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C3H.sl.HeJ%20IGKV.C3H.sl.HeJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_C57BL_6J_IGKV_rev_1_gapped.fasta` | 32,423 | `8ef22d32273bca9273ba13f724aba108da1c3fcea367d3a2e9a7032cb64ae3e7` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C57BL.sl.6J%20IGKV.C57BL.sl.6J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_C57BL_6J_IGKV_rev_1_ungapped.fasta` | 28,375 | `0fea63ec704a7765aeba732db425413de59809b58bcded8f7fbd9fa37a6b614a` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C57BL.sl.6J%20IGKV.C57BL.sl.6J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_CAST_EiJ_IGKV_rev_1_gapped.fasta` | 31,328 | `fdd1cf55eb19bbf7d468cdc7535aa7d45377be7c291e0e2abe863fa98f9c5ee7` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CAST.sl.EiJ%20IGKV.CAST.sl.EiJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_CAST_EiJ_IGKV_rev_1_ungapped.fasta` | 27,445 | `97a3b945d6b20c9f2be2cbd7c74ff690c41de63aa9bfed66d14c14bb8ac3a0ca` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CAST.sl.EiJ%20IGKV.CAST.sl.EiJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_CBA_J_IGKV_rev_1_gapped.fasta` | 29,211 | `990ec4940a89eb9f39ffb92af502c80af9e0a249edb154ee77a6c6a56d61fbe3` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CBA.sl.J%20IGKV.CBA.sl.J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_CBA_J_IGKV_rev_1_ungapped.fasta` | 25,547 | `dd66778b9bd3ebc6ac7981efea70b35979791553d5ba9443428224fa6a876821` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CBA.sl.J%20IGKV.CBA.sl.J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_DBA_1J_IGKV_rev_1_gapped.fasta` | 37,053 | `17af8b00fc80afc84e2aebf61ea320246555a61d40e19a087b40354c3c180634` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.1J%20IGKV.DBA.sl.1J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_DBA_1J_IGKV_rev_1_ungapped.fasta` | 32,396 | `b015eddaa9076f2986d6c546ce71f58d830036d5b215038d06e7992674cbf279` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.1J%20IGKV.DBA.sl.1J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_DBA_2J_IGKV_rev_1_gapped.fasta` | 35,632 | `b8cce580f6456aeb32814750b4e602f19071adf36ff1fa221a183a671bf713a1` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.2J%20IGKV.DBA.sl.2J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_DBA_2J_IGKV_rev_1_ungapped.fasta` | 31,202 | `3bb06190f2e7e06f8b0e9cecad70ccbb0c07c1c9414e702c6e6fcc8412097cc3` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.DBA.sl.2J%20IGKV.DBA.sl.2J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_LEWES_EiJ_IGKV_rev_1_gapped.fasta` | 30,974 | `b460cd93bd1fc167fc382f979830fdf5b314a1e46a514bbc2e4c23b85c3aa205` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.LEWES.sl.EiJ%20IGKV.LEWES.sl.EiJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_LEWES_EiJ_IGKV_rev_1_ungapped.fasta` | 27,156 | `fbe6d68ec325ceed1d7c45870a95d2cafe591f414d9326155714aeb423612428` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.LEWES.sl.EiJ%20IGKV.LEWES.sl.EiJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_MRL_MpJ_IGKV_rev_1_gapped.fasta` | 25,632 | `84b37274ee4d62d9ac62d8b665a15fec6d62e659636dc526c0d80b155db23d38` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MRL.sl.MpJ%20IGKV.MRL.sl.MpJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_MRL_MpJ_IGKV_rev_1_ungapped.fasta` | 22,534 | `18d96fd39b3afc619671b692debf2e0c31587b19a45b784d737311a4faddd4ac` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MRL.sl.MpJ%20IGKV.MRL.sl.MpJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_MSM_MsJ_IGKV_rev_1_gapped.fasta` | 29,576 | `5d3c96606c1f055ac2a8098439df89d2a2d92c4e523f70016f6f54c44d6120be` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MSM.sl.MsJ%20IGKV.MSM.sl.MsJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_MSM_MsJ_IGKV_rev_1_ungapped.fasta` | 25,855 | `5bcfa3e3d9a608ae17166cdc9490d8fd218d5afae00f06e1b6de4f03f183da1b` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MSM.sl.MsJ%20IGKV.MSM.sl.MsJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_NOD_ShiLtJ_IGKV_rev_1_gapped.fasta` | 22,067 | `cdb5b03d82225063f3edc7ee676e580d14950ca624a923bab1aa3f5b8c75d75a` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOD.sl.ShiLtJ%20IGKV.NOD.sl.ShiLtJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_NOD_ShiLtJ_IGKV_rev_1_ungapped.fasta` | 19,481 | `6a67ca25a2bda4e89aac408a9e239bb883b33812d50640c26d69537fc75077ae` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOD.sl.ShiLtJ%20IGKV.NOD.sl.ShiLtJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_NOR_LtJ_IGKV_rev_1_gapped.fasta` | 28,474 | `6f23900ba32273797f9f31120cf1ffafce2a8f9d1ae6ff2687293ca56b784bac` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOR.sl.LtJ%20IGKV.NOR.sl.LtJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_NOR_LtJ_IGKV_rev_1_ungapped.fasta` | 25,075 | `de7cf130909ce895b18dcb5ac17376b70f5f50a6d6f23456d61ec0776ee64d31` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOR.sl.LtJ%20IGKV.NOR.sl.LtJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_NZB_BlNJ_IGKV_rev_1_gapped.fasta` | 37,415 | `dce4b55e0c9ee9412ebcc56b0c9fcaf833ea4934c0eef0ed0f9ff1bf56bf16fa` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NZB.sl.BlNJ%20IGKV.NZB.sl.BlNJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_NZB_BlNJ_IGKV_rev_1_ungapped.fasta` | 32,768 | `022d1b85457d9553360113ad533c21c23fc37ca914eef4df6192d51bd0af527e` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NZB.sl.BlNJ%20IGKV.NZB.sl.BlNJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_PWD_PhJ_IGKV_rev_1_gapped.fasta` | 31,701 | `e81ca579499e4662f4f76c86c3279b1d5030f195d3678c26a1dbb3420e31b072` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.PWD.sl.PhJ%20IGKV.PWD.sl.PhJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_PWD_PhJ_IGKV_rev_1_ungapped.fasta` | 27,717 | `265d6e2d4fb96759f14f0b2f540aa5be2f04ec4e0f3f8a144e61c4017ea20e4e` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.PWD.sl.PhJ%20IGKV.PWD.sl.PhJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_SJL_J_IGKV_rev_1_gapped.fasta` | 23,864 | `2b724c0e3978d4c33204250f5ecb15d3db9573349a1871d1b699ec6bd4ab9d24` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.SJL.sl.J%20IGKV.SJL.sl.J/1/gapped> |
| `ogrdb/mouse/Mus_musculus_SJL_J_IGKV_rev_1_ungapped.fasta` | 20,855 | `f257d361b4afd5b814113efa1c5d2cc47f6df99ac92212f9cf9eb939329af30c` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.SJL.sl.J%20IGKV.SJL.sl.J/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_A_J_IGLV_rev_2_gapped.fasta` | 1,084 | `f11e9e78bc4d81051876f58f60b935bc2e20373662f37d3868aed11129362180` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.A.sl.J%20IGLV.A.sl.J/2/gapped> |
| `ogrdb/mouse/Mus_musculus_A_J_IGLV_rev_2_ungapped.fasta` | 962 | `882257676ac7ac3505017c23ffb26acfe9bd228ba05029d00792a98154670066` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.A.sl.J%20IGLV.A.sl.J/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_A_J_IGKV_rev_2_gapped.fasta` | 36,347 | `2dee6ed635d32b4a72ea8f12aa2b33eabbfcdf5ad25eb31fd5ff96d39be3c2f4` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.A.sl.J%20IGKV.A.sl.J/2/gapped> |
| `ogrdb/mouse/Mus_musculus_A_J_IGKV_rev_2_ungapped.fasta` | 31,823 | `bca8120eec0e93ac98d00a08e0ed7aeb1a747c80bb66d30af312b5c931ebad8a` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.A.sl.J%20IGKV.A.sl.J/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_129S1_SvImJ_IGKV_rev_2_gapped.fasta` | 32,417 | `010d8f4783a41763fa068a5159b92f9ee629f495f4ee500c04c4315a554f1001` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.129S1.sl.SvImJ%20IGKV.129S1.sl.SvImJ/2/gapped> |
| `ogrdb/mouse/Mus_musculus_129S1_SvImJ_IGKV_rev_2_ungapped.fasta` | 28,376 | `a3f2a8bfa5aac737fff1c04b46c48c1965d734e79a5ef5de822f07e44fc7494e` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.129S1.sl.SvImJ%20IGKV.129S1.sl.SvImJ/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_MSM_MsJ_IGH_rev_1_gapped.fasta` | 28,771 | `00fbf9b482f13d6c39dab446d4c67a3710113c23a5af3cef3fc34202db3851e5` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MSM.sl.MsJ%20IGH.MSM.sl.MsJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_MSM_MsJ_IGH_rev_1_ungapped.fasta` | 26,689 | `1a8d2cb184b72b2b853f8d3a375830086b18e348539c4a5e93841cca5c32878c` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MSM.sl.MsJ%20IGH.MSM.sl.MsJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_NOD_ShiLtJ_IGH_rev_1_gapped.fasta` | 28,767 | `92d408bb717adc3b25fddd33a573b4137e9c4193be6debdf2d6bf297b4e4dd91` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOD.sl.ShiLtJ%20IGH.NOD.sl.ShiLtJ/1/gapped> |
| `ogrdb/mouse/Mus_musculus_NOD_ShiLtJ_IGH_rev_1_ungapped.fasta` | 26,699 | `e564a13a7847397a38fcbf43e7c12a83a801245a2394222c17b5826bdff7a455` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.NOD.sl.ShiLtJ%20IGH.NOD.sl.ShiLtJ/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_IGKJ_all_strains_rev_1_gapped.fasta` | 597 | `f9a30527773ef84e08fd6802c6bac693ed7f375887740ca06e8a9cf55e7d0745` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.IGKJ%20%28all%20strains%29/1/gapped> |
| `ogrdb/mouse/Mus_musculus_IGKJ_all_strains_rev_1_ungapped.fasta` | 597 | `f9a30527773ef84e08fd6802c6bac693ed7f375887740ca06e8a9cf55e7d0745` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.IGKJ%20%28all%20strains%29/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_IGLJ_all_strains_rev_1_gapped.fasta` | 382 | `32358f5a892dbc5d5789e06f94e3a2e13461b364a03ab410468f7640f284e1ab` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.IGLJ%20%28all%20strains%29/1/gapped> |
| `ogrdb/mouse/Mus_musculus_IGLJ_all_strains_rev_1_ungapped.fasta` | 382 | `32358f5a892dbc5d5789e06f94e3a2e13461b364a03ab410468f7640f284e1ab` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.IGLJ%20%28all%20strains%29/1/ungapped> |
| `ogrdb/mouse/Mus_musculus_BALB_c_IGH_rev_3_gapped.fasta` | 56,378 | `df75cc3663baa7f973d5e5f8c711bbcf0a6e4721014850a3560ae637d24d31dc` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.BALB.sl.c%20IGH.BALB.sl.c/3/gapped> |
| `ogrdb/mouse/Mus_musculus_BALB_c_IGH_rev_3_ungapped.fasta` | 52,355 | `773eb7b5b7e6fa1c55ba1d177a001453f260af4771be21e7481cb6dfb72d2b23` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.BALB.sl.c%20IGH.BALB.sl.c/3/ungapped> |
| `ogrdb/mouse/Mus_musculus_BALB_c_ByJ_IGLV_rev_2_gapped.fasta` | 1,084 | `04a0ba9732e90e5b3e20cffbf1b30d218bb4d27e3f8490081c4a4181f34485bf` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.BALB.sl.c.sl.ByJ%20IGLV.BALB.sl.c.sl.ByJ/2/gapped> |
| `ogrdb/mouse/Mus_musculus_BALB_c_ByJ_IGLV_rev_2_ungapped.fasta` | 962 | `bf9daf268ffd2a89c83106a2ec4d0ccfc860db82f49ecd17982159012dff785c` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.BALB.sl.c.sl.ByJ%20IGLV.BALB.sl.c.sl.ByJ/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_129S1_SvImJ_IGLV_rev_3_gapped.fasta` | 1,084 | `4c6bba9a9bc015b712bd61f775f962a30cc5f2f74b9241509da5a70242263ee7` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.129S1.sl.SvImJ%20IGLV.129S1.sl.SvImJ/3/gapped> |
| `ogrdb/mouse/Mus_musculus_129S1_SvImJ_IGLV_rev_3_ungapped.fasta` | 962 | `5714e590b9ec53ba129f753898aac18a8b32166ae48f82f8915681143cb1eb07` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.129S1.sl.SvImJ%20IGLV.129S1.sl.SvImJ/3/ungapped> |
| `ogrdb/mouse/Mus_musculus_PWD_PhJ_IGH_rev_2_gapped.fasta` | 31,523 | `dd71229d854aa5a023e8a52c487ade7adcc266b3a2a7bb8cce70399e384f4e60` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.PWD.sl.PhJ%20IGH.PWD.sl.PhJ/2/gapped> |
| `ogrdb/mouse/Mus_musculus_PWD_PhJ_IGH_rev_2_ungapped.fasta` | 29,254 | `a32c62485c076cf5dbd27bb152fd61484c16d6dcabd653cb9219a171540e0dbf` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.PWD.sl.PhJ%20IGH.PWD.sl.PhJ/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_C57BL_6_IGH_rev_5_gapped.fasta` | 35,235 | `27403baa82141e88a065ddedbc9fc6b4bc4594fc9ecf64d8c4056e98faf4d160` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C57BL.sl.6%20IGH.C57BL.sl.6/5/gapped> |
| `ogrdb/mouse/Mus_musculus_C57BL_6_IGH_rev_5_ungapped.fasta` | 32,745 | `89ab98c0b142b3cca4d960c1833b71884b30235f5801d904fbae710fbbfccb72` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.C57BL.sl.6%20IGH.C57BL.sl.6/5/ungapped> |
| `ogrdb/mouse/Mus_musculus_CAST_EiJ_IGH_rev_2_gapped.fasta` | 29,759 | `6a6f26ccfc1e90d1a3754f5fb3f9f7d82a69ff53a36a3095a0fbd9b92e25305b` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CAST.sl.EiJ%20IGH.CAST.sl.EiJ/2/gapped> |
| `ogrdb/mouse/Mus_musculus_CAST_EiJ_IGH_rev_2_ungapped.fasta` | 27,621 | `6dfab34abe3250707ea3124e4f7b0f695e316fe8077df5d1f59102be46e8b9de` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CAST.sl.EiJ%20IGH.CAST.sl.EiJ/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_CAST_EiJ_IGLV_rev_2_gapped.fasta` | 3,211 | `662f79704952bfa55e22ad6bcd5ff7a423612ecebfaf355e690e093b15914878` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CAST.sl.EiJ%20IGLV.CAST.sl.EiJ/2/gapped> |
| `ogrdb/mouse/Mus_musculus_CAST_EiJ_IGLV_rev_2_ungapped.fasta` | 2,846 | `c5e8b63b34d2e7301744ea172edefb58c78b946ef89aa1e89fa6799745944fde` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.CAST.sl.EiJ%20IGLV.CAST.sl.EiJ/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_MSM_MsJ_IGLV_rev_2_gapped.fasta` | 1,792 | `57ed1116a448959dab032ebed3b39e91eaa411af0683bfa913778b3cc505eb6f` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MSM.sl.MsJ%20IGLV.MSM.sl.MsJ/2/gapped> |
| `ogrdb/mouse/Mus_musculus_MSM_MsJ_IGLV_rev_2_ungapped.fasta` | 1,590 | `4178a8f0f916c9c1bb288c8773f5e637640d613d49f80221e2e55e70c43c51fd` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.MSM.sl.MsJ%20IGLV.MSM.sl.MsJ/2/ungapped> |
| `ogrdb/mouse/Mus_musculus_LEWES_EiJ_IGH_rev_2_gapped.fasta` | 26,827 | `3275f104739ac9fef6981cf885b8cf31b774feae1af4c85f6aa2702dd0b6c25b` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.LEWES.sl.EiJ%20IGH.LEWES.sl.EiJ/2/gapped> |
| `ogrdb/mouse/Mus_musculus_LEWES_EiJ_IGH_rev_2_ungapped.fasta` | 24,917 | `2477e37d1e6f6199f8e405d09656c1c359e641557bc1667bed4f7442ad31b367` | <https://ogrdb.airr-community.org/api_v2/germline/set/10090.LEWES.sl.EiJ%20IGH.LEWES.sl.EiJ/2/ungapped> |

## 5. HGNC Comparison of Orthology Predictions (HCOP), human to mouse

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
- **Bundled:** `orthologues/human_mouse_hcop_fifteen_column.txt.gz`, unchanged. It is the
  table decoupler's `translate()` reads to map human gene symbols (CollecTRI, hallmark sets) to
  mouse.
- **Changes:** none.

## 6. IgBLAST annotation files (as the igblast conda package installs them)

- **Where:** `/opt/conda/share/igblast/` (`internal_data/`, `optional_file/`), installed by the
  bioconda package `igblast` 1.22.0 with the program. They are not under `/opt/magic/data/` and
  are not listed in `MANIFEST.json`.
- **Terms:** "This software is freely available to the public for use. The National Library of
  Medicine and the U.S. Government have not placed any restriction on its use or reproduction."
  (<https://ncbi.github.io/igblast/dev/copyright.html>).
- **Note:** NCBI does not state the provenance of each annotation file; the IgBLAST
  documentation says that "All IMGT germline databases are from IMGT/V-QUEST reference directory
  sets". No germline database (V, D, J FASTA or BLAST database) is installed with the package.

## 7. LIANA+ ligand-receptor resource (as the liana package installs it)

- **Where:** `/opt/conda/lib/python3.13/site-packages/liana/resource/omni_resource.csv`,
  2,004,367 bytes, sha256 `65e46a428818c0600de66c1574c94ff2f5dc80859998321c03a956d330dd67fb`,
  installed unchanged from the hash-pinned `liana` 2.1.2 wheel (package licence BSD-3-Clause;
  liana states no separate licence for the data). Not under `/opt/magic/data/`.
- **What it holds:** one table of ligand-receptor pairs with a `resource` column; the
  `consensus` resource is LIANA's default. Rows per resource in this file:

  | Resource | Rows | Licence (as OmniPath records it, unless stated) | Non-commercial |
  |---|---|---|---|
  | consensus | 4,620 | built from CellPhoneDB, CellChatDB, ICELLNET, connectomeDB2020 and CellTalkDB, plus curated pairs from Cellinker and SignaLink3; carries the terms of each | **yes, in part** (Cellinker; CellPhoneDB, see below) |
  | mouseconsensus | 3,989 | the consensus mapped to mouse (NCBI HomoloGene); as consensus | **yes, in part** |
  | baccin2019 | 1,648 | CC BY-NC 4.0 | **yes** |
  | cellcall | 1,123 | Artistic-2.0 | no |
  | cellchatdb | 1,912 | GPL-3.0 | no |
  | cellinker | 3,700 | CC BY-NC 4.0 | **yes** |
  | cellphonedb | 1,223 | conflicting: MIT (OmniPath; code repository); CC BY-NC-ND 4.0 (website: "Online content created and hosted by the Wellcome Sanger Institute is, unless otherwise stated, licensed under a Creative Commons Attribution-NonCommercial-NoDerivs 4.0 License.") | **possibly** |
  | celltalkdb | 3,392 | GPL-3.0 | no |
  | connectomedb2020 | 2,266 | MIT | no |
  | embrace | 1,650 | CC BY 4.0 | no |
  | guide2pharma | 665 | ODbL / CC BY-SA 4.0 ("The Guide to PHARMACOLOGY database is licensed under the Open Data Commons Open Database License (ODbL).") | no (share-alike) |
  | hpmr | 595 | CC BY-NC 4.0 | **yes** |
  | icellnet | 738 | GPL-3.0 | no |
  | italk | 2,566 | CC BY-NC-SA ("License: CC-BY-NC-SA" in the package DESCRIPTION) | **yes** |
  | kirouac2010 | 152 | CC BY-NC-ND 3.0 ("This license does not permit commercial exploitation or the creation of derivative works without specific permission.") | **yes** |
  | lrdb | 3,228 | GPL-3.0 (via SingleCellSignalR) | no |
  | ramilowski2015 | 1,889 | CC BY 4.0 | no |

  SignaLink3, a source of curated pairs in the consensus, is CC BY-SA 3.0 (share-alike).
- **Non-commercial parts, by name:** Cellinker (also inside the consensus), Baccin2019, HPMR,
  iTALK and Kirouac2010; CellPhoneDB, whose website states CC BY-NC-ND 4.0 while OmniPath
  records MIT. OmniPath, from which LIANA builds the resource, states: "The data redistributed
  by the OmniPath web service doesn't have a license, each original resource carries over its
  license." (<https://omnipathdb.org/>).
- **Citation:** Dimitrov D, Schäfer PSL, Farr E, Rodriguez-Mier P, et al. LIANA+ provides an
  all-in-one framework for cell–cell communication inference. Nat Cell Biol 2024;26(9):1613-1622.
  <https://doi.org/10.1038/s41556-024-01469-w>.
