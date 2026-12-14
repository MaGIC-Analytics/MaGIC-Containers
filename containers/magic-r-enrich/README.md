# magic-r-enrich

R 4.5 / Bioconductor 3.22 image for the magic modules `PATHWAY`, `GSVA`, `WGCNA` and
`STRING_PPI`, with bundled MSigDB 2026.1 gene-set tables and STRING v12.0 tables.
Image: `ghcr.io/magic-analytics/magic-r-enrich:1.0.1` (tag = `VERSION`; changes at the end).
The image holds packages and bundled data only; the analysis scripts live in `magic-modules`.
The two helper scripts in `bin/` are data-build tools. Licences and attribution: `ATTRIBUTION.md` (also at
`/opt/magic/data/ATTRIBUTION.md`).

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (405 packages in total, every one pinned by URL and md5):

| conda package | version and build | channel | R library |
|---|---|---|---|
| `r-base` | 4.5.3 `hd9d65d3_7` | conda-forge | R 4.5.3 |
| `bioconductor-fgsea` | 1.36.2 `r45ha27e39d_0` | bioconda | fgsea |
| `bioconductor-clusterprofiler` | 4.18.4 `r45hdfd78af_0` | bioconda | clusterProfiler |
| `bioconductor-enrichplot` | 1.30.5 `r45hdfd78af_0` | bioconda | enrichplot |
| `r-cowplot` | 1.2.0 `r45hc72bb7e_2` | conda-forge | cowplot (`cowplot::plot_grid()` in `pathway.R`) |
| `bioconductor-gsva` | 2.4.9 `r45h262fe30_0` | bioconda | GSVA (2.x parameter API: `gsvaParam`, `ssgseaParam`) |
| `bioconductor-biocparallel` | 1.44.0 `r45ha27e39d_1` | bioconda | BiocParallel (`BiocParallel::` in `pathway.R` and `gsva.R`) |
| `r-wgcna` | 1.74 `r45h0df16ae_1` | bioconda | WGCNA |
| `r-igraph` | 2.3.4 `r45h58b3285_0` | conda-forge | igraph |
| `r-ggraph` | 2.2.2 `r45h3697838_0` | conda-forge | ggraph |
| `bioconductor-complexheatmap` | 2.26.1 `r45hdfd78af_0` | bioconda | ComplexHeatmap |
| `r-circlize` | 0.4.18 `r45hc72bb7e_0` | conda-forge | circlize (`circlize::colorRamp2()` in `gsva.R` and `wgcna.R`) |
| `r-ggplot2` | 4.0.5 `r45h9cad52b_0` | conda-forge | ggplot2 |
| `r-ggrepel` | 0.9.8 `r45h3697838_0` | conda-forge | ggrepel |
| `r-data.table` | 1.18.6.1 `r45hbd9402d_0` | conda-forge | data.table |
| `r-jsonlite` | 2.0.0 `r45hddc5280_2` | conda-forge | jsonlite |
| `r-optparse` | 1.9.1 `r45hacb3a79_0` | conda-forge | optparse |
| `r-ragg` | 1.5.2 `r45h9f1dc4d_0` | conda-forge | ragg |
| `r-msigdbr` | 26.1.1 `r45hacb3a79_0` | conda-forge | msigdbr (gene-set export only) |
| `r-babelgene` | 22.9 `r45hc72bb7e_4` | conda-forge | babelgene (ortholog table of the mouse rule) |
| `procps-ng` | 4.0.6 `h3cf9a74_1` | conda-forge | (`ps`, needed by Nextflow's task wrapper) |

Every R package the module templates load with `library()` or call as `pkg::` is a direct entry
(checked for 1.0.1; base and recommended R packages excepted). In 1.0.0, `r-cowplot`,
`r-circlize` and `bioconductor-biocparallel` arrived only as dependencies of other packages
(`enrichplot`, `ComplexHeatmap`, `fgsea`, ...); 1.0.1 pins them at the versions already locked,
and the lock file did not change. The STRINGdb package is **not** installed (it contacts
string-db.org on every load); a test asserts its absence.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest; linux/amd64 manifest `sha256:fd932cb5baacb572f3c41e9230c5b0cef4a7b26c211f1e247197adda3898fd00`).
Fonts come with `r-base` (`fonts-conda-ecosystem`); the fontconfig cache is built at build time.

## Environment contract

- `PATH=/opt/magic/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `R`, `Rscript`, `bash`, `ps` and the two helpers resolve without `conda activate` and without
  the entrypoint.
- `MAGIC_DATA_DIR=/opt/magic/data` (the bundled tables, below).
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
- `R_LIBS_USER`, `R_PROFILE_USER`, `R_ENVIRON_USER` point under `/opt/magic/nonexistent/`, which
  does not exist, so a home-directory R library, `.Rprofile` or `.Renviron` never leaks in.
- Default user `mambauser` (uid 57439); runs under any uid. Everything under `/opt` is owned by
  root, world-readable and not world-writable. Works on a read-only image with `--cleanenv` and
  `--no-home` under Apptainer.
- No package cache, no downloaded archive in any layer (`micromamba clean -afy` in the install
  layer; the lock file is bind-mounted into the build, not copied).
- `OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1` (since 1.0.1): BLAS and
  OpenMP code run single-threaded. The image's BLAS is OpenBLAS 0.3.34, the pthreads build;
  uncapped, it starts one thread per visible core in every R process (32 on the 32-core
  workstation), on top of the parallelism a module asks for (`gsva` forks
  `MulticoreParam(workers = cpus)`, `wgcna` runs `nThreads = cpus`), so multi-process R tasks
  would oversubscribe a shared cluster node. With the caps a task uses
  only what its module requests (`task.cpus`). MKL is not in the image; `MKL_NUM_THREADS` keeps
  the cap if an MKL BLAS ever replaces OpenBLAS. Check `thread_caps`: the three variables are
  `1` and the R process holds one thread after a BLAS call.
- **Apptainer and host values:** checked for 1.0.1 with Apptainer 1.6.0 on the workstation
  (`docker-daemon:` image). Under `apptainer exec --no-home` **without** `--cleanenv`, a host
  `OMP_NUM_THREADS=8` (or `OPENBLAS_NUM_THREADS=8`) does **not** reach the container: R sees `1`
  and runs one thread. Host variables the image does not set do pass through. A value set with
  `APPTAINERENV_OMP_NUM_THREADS=8` or `--env OMP_NUM_THREADS=8` (also with `--cleanenv`) does
  override the image, and so does any `export` in the task script that runs inside the
  container. The converted image writes the variables as
  `export OMP_NUM_THREADS="${OMP_NUM_THREADS:-"1"}"` (`/.singularity.d/env/10-docker2singularity.sh`),
  so a runtime that passes the host value into that script would let the host value win.
  Other Apptainer or Singularity versions were not checked. The image does not work around
  either behaviour; check the cluster's version.
- `MAMBA_ROOT_PREFIX=/opt/conda` and the other `MAMBA_*` variables come from the base image.

### Conda activation scripts and the decision taken

`/opt/conda/etc/conda/activate.d/` holds, after the install:

| Script | Sets | Needed at run time? |
|---|---|---|
| `activate-binutils_linux-64.sh`, `activate-gcc_linux-64.sh`, `activate-gxx_linux-64.sh` | compiler variables (`CC`, `CXX`, `CFLAGS`, `LD`, …) | No: nothing is compiled at run time. Not baked in. |
| `activate-r-base.sh` | runs `R CMD javareconf`; sets `RSTUDIO_WHICH_R` | No: no Java, no RStudio. Not baked in. |
| `libglib_activate.sh` | prepends `$CONDA_PREFIX/share` to `XDG_DATA_DIRS` | No: GLib/GTK data lookup only; R graphics (ragg, pdf, Cairo png) need it not. Not baked in. |
| `libxml2-split_activate.sh` | appends the conda XML catalog to `XML_CATALOG_FILES` | No: XML catalogs (DocBook/XSLT) are not used. Not baked in. |

## Bundled data (`$MAGIC_DATA_DIR` = `/opt/magic/data`)

```text
/opt/magic/data/
  ATTRIBUTION.md
  msigdb/MANIFEST.json
  msigdb/human/genesets.tsv.gz
  msigdb/mouse/genesets.tsv.gz
  string/human/edges.tsv.gz   string/human/nodes.tsv.gz
  string/mouse/edges.tsv.gz   string/mouse/nodes.tsv.gz
  string/MANIFEST.json
```

All tables are tab-separated with a header row, no quoting, gzip-compressed without a timestamp
and sorted in C-locale order, so a rebuild from the same inputs gives byte-identical files
(checked: two exports, and the build versus a networked re-export, gave the same sha256).

### Gene sets: `msigdb/<species>/genesets.tsv.gz`

Columns `db_key`, `collection`, `subcollection`, `gs_name`, `ensembl_gene`, `gene_symbol`; one
row per gene per set. Every row has a non-empty `ensembl_gene` and `gene_symbol`; `subcollection`
is the empty string for `hallmark` and never `NA`; no duplicate rows.

| `db_key` | MSigDB source (codes read from `msigdbr_collections()` at build time) |
|---|---|
| `hallmark` | H |
| `c2` | C2 `CGP`, `CP`, `CP:PID`, `CP:WIKIPATHWAYS` (all of C2 except the four below) |
| `kegg` | C2 `CP:KEGG_MEDICUS` |
| `reactome` | C2 `CP:REACTOME` |
| `go_bp`, `go_mf`, `go_cc` | C5 `GO:BP`, `GO:MF`, `GO:CC` |

Stripped (in no key, absent from the image; the build fails if any set remains, by code or by
name prefix): C2 `CP:KEGG_LEGACY` (186 sets) and C2 `CP:BIOCARTA` (292 sets). Mouse rule: the
mouse table is the human collections mapped to mouse orthologs by msigdbr
(`db_species = "HS"`, `species = "Mus musculus"`), so set names are the human ones and the
collection codes are the human codes (`H`, `C2`, `C5`); mouse-native MH/M2/M5 are not bundled.

| species | `db_key` | sets | genes | rows | rows dropped (missing ID) | duplicate rows removed |
|---|---|---|---|---|---|---|
| human | `hallmark` | 50 | 4391 | 7331 | 0 | 0 |
| human | `c2` | 4695 | 22230 | 459363 | 0 | 33680 |
| human | `kegg` | 658 | 2793 | 9685 | 0 | 0 |
| human | `reactome` | 1839 | 13012 | 113653 | 0 | 0 |
| human | `go_bp` | 7538 | 18320 | 622223 | 0 | 174 |
| human | `go_mf` | 1872 | 16048 | 112290 | 0 | 37 |
| human | `go_cc` | 1080 | 15003 | 104193 | 0 | 16 |
| mouse | `hallmark` | 50 | 4390 | 7345 | 3 | 31 |
| mouse | `c2` | 4694 | 17546 | 448070 | 82 | 38766 |
| mouse | `kegg` | 658 | 2718 | 9442 | 0 | 1384 |
| mouse | `reactome` | 1839 | 10759 | 98774 | 17 | 7015 |
| mouse | `go_bp` | 7535 | 15983 | 590649 | 206 | 13789 |
| mouse | `go_mf` | 1870 | 14439 | 105359 | 29 | 4425 |
| mouse | `go_cc` | 1080 | 13403 | 99395 | 45 | 2706 |

Six human sets have no mouse row after ortholog mapping:
`DONG_LUNG_ADENOCARCINOMA_FERROPTOSIS_LNCRNA` (c2), `GOBP_FORMATION_OF_QUADRUPLE_SL_U4_U5_U6_SNRNP`,
`GOBP_NEGATIVE_REGULATION_OF_INTERLEUKIN_21_PRODUCTION`, `GOBP_NEGATIVE_REGULATION_OF_RESPONSE_TO_DRUG`,
`GOMF_MIRNA_INHIBITOR_ACTIVITY_VIA_BASE_PAIRING`, `GOMF_TRIPLET_CODON_AMINO_ACID_ADAPTOR_ACTIVITY`.
(Human "duplicate rows" are MSigDB members listed twice under different source identifiers that
resolve to the same Ensembl gene and symbol.)

**Custom gene-set tables** (`--pathway_geneset_db`): a directory holding a `genesets.tsv.gz` in
this format. The `PATHWAY` and `GSVA` modules accept any `db_key` matching `^[a-z0-9_]{1,64}$`
and tables with fewer keys; the seven keys above are only the default
selection. The helper's `--validate` mode is stricter (it checks tables the helper produced).

### `msigdb/MANIFEST.json` keys

`msigdb_release` (string, MSigDB `db_version`, here `"2026.1.Hs"`; the `PATHWAY` and `GSVA` modules record it),
`msigdbr_version`, `babelgene_version`, `source` (`url`, `file`, `md5`, `sha256` of the msigdbr
data zip), `build_date`, `db_species` (`"HS"`), `db_keys` (the seven keys), `db_key_pattern`,
`columns`, `stripped_subcollections` (`collection`, `subcollection`, `n_sets` from
`msigdbr_collections()`), `species`. `species.<human|mouse>` holds `species` (the msigdbr
species name), `file`, `n_rows`, `n_sets`, `n_rows_dropped_missing_id`,
`n_rows_duplicate_removed`, `stripped_sets` (sets removed for that species) and `db_keys`;
`db_keys.<key>` holds the mouse rule and counts: `db_species` (`"HS"`), `target_species`,
`sources` (the `collection`/`subcollection` codes that fed the key), `n_sets`, `n_genes`,
`n_rows`, `n_rows_dropped_missing_id`, `n_rows_duplicate_removed`.

### STRING: `string/<species>/edges.tsv.gz`, `nodes.tsv.gz`

- `edges.tsv.gz`: `ensembl_gene_a`, `ensembl_gene_b`, `combined_score`; undirected, each gene
  pair once with `ensembl_gene_a` < `ensembl_gene_b` (C locale), no self pairs, score >= 400.
- `nodes.tsv.gz`: `string_id`, `ensembl_gene`, `gene_symbol` (STRING `preferred_name`); every
  STRING protein with an Ensembl gene, with or without edges.

| species | taxon | proteins | nodes | edges | link rows read | below 400 |
|---|---|---|---|---|---|---|
| human | 9606 | 19699 | 19699 | 929472 | 13715404 | 11856460 |
| mouse | 10090 | 21840 | 21840 | 818448 | 12684354 | 11047458 |

No protein lacked an Ensembl gene, no edge was dropped for an unmapped end or a self pair.

### `string/MANIFEST.json` keys

`string_version` (string, `"12.0"`; the `STRING_PPI` module records it), `score_floor` (400),
`build_date`, `columns`, `taxon_ids` (`human`: `"9606"`, `mouse`: `"10090"`), `species`.
`species.<human|mouse>` holds `taxon_id`, `files`, `sources` (`url`, `file`, `sha256` of each
download), `n_proteins`, `n_nodes`, `n_edges`, `n_link_rows`, `n_link_rows_below_floor`,
`n_link_rows_unmapped`, `n_link_rows_self`.

### Pinned sources (checked by the build)

| Input | Pin |
|---|---|
| msigdbr data `https://zenodo.org/records/18968178/files/msigdb.2026.1.zip?download=1` | sha256 `84c8ff3270db946ced2a7a4beacf866a3d4ce138af2cbdb1dae76eacb4d4c576` (`ADD --checksum`), md5 `512ba99c6827141a9d471972b812d4ac` (checked by `md5sum` and against msigdbr's own expected md5) |
| `https://stringdb-downloads.org/download/protein.links.v12.0/9606.protein.links.v12.0.txt.gz` | sha256 `3e22f32572211aa341d5b4bd08d30c32e693e294603202120936872f87719d4f` |
| `.../protein.info.v12.0/9606.protein.info.v12.0.txt.gz` | sha256 `144de4b0d98c6a7dfde6ddc2591cf88657f27b989eadff4f501450c3ed1f0f1c` |
| `.../protein.aliases.v12.0/9606.protein.aliases.v12.0.txt.gz` | sha256 `b65f730b993ed0c1bd72edf4565d3d425db42861101b29699704810e8f125680` |
| `.../protein.links.v12.0/10090.protein.links.v12.0.txt.gz` | sha256 `803775e1d1a47864561e41944bf1f988094a836991e7cf13e4229233fc8cff3d` |
| `.../protein.info.v12.0/10090.protein.info.v12.0.txt.gz` | sha256 `ededc5cefddea16013c4d8f7d5a1080efea22d4b3f1f090c27019eb1d5209c08` |
| `.../protein.aliases.v12.0/10090.protein.aliases.v12.0.txt.gz` | sha256 `2f1ccd371548d9db5784d341984209431a26573c3b34f16161bfe9052168159c` |

The tables are built in a separate `data` build stage; the export steps run with
`RUN --network=none`, which proves msigdbr used the pinned file (it would otherwise try to
download and fail). Only `/opt/magic/data` is copied into the final image: no raw download and
no msigdbr cache (which still holds the stripped sets) is in any layer.

Measured (1.0.0 build of 2026-12-08; the 1.0.1 build of 2026-12-11 gives the same figures): image
2.95 GB (`docker image ls`); `/opt/magic/data` 32 MB
(`du -sm`): `msigdb/human/genesets.tsv.gz` 11,252,240 bytes, `msigdb/mouse/genesets.tsv.gz`
10,699,852, `string/human/edges.tsv.gz` 5,581,257, `string/human/nodes.tsv.gz` 216,090,
`string/mouse/edges.tsv.gz` 4,845,433, `string/mouse/nodes.tsv.gz` 235,965,
`msigdb/MANIFEST.json` 8,194, `string/MANIFEST.json` 2,790. Budget: 500 MB.

## Building tables for another species (helper scripts)

Both helpers are on `PATH` (`/opt/magic/bin`), parse options with optparse, support `--help` and
run under any uid.

`magic-export-genesets.R --species NAME --outdir DIR --cache_dir DIR [--manifest FILE] [--label KEY]`
exports the seven keys for any species msigdbr knows (`msigdbr::msigdbr_species()`), always from
the human MSigDB mapped to that species. **It needs internet access and a writable cache
directory:** the image does not contain the msigdbr data, so the first run downloads the data
file pinned by the installed msigdbr into `--cache_dir`. Without network it exits non-zero with
a message saying so and leaves no `genesets.tsv.gz`. `--manifest` creates or updates a
`MANIFEST.json` in the format above. `magic-export-genesets.R --validate FILE` checks a table it
produced (exit 0 = valid).

```bash
docker run --rm --network host -u "$(id -u):$(id -g)" -v "$PWD/out:/work" -w /work \
  ghcr.io/magic-analytics/magic-r-enrich:1.0.1 \
  magic-export-genesets.R --species "Danio rerio" --outdir /work/zebrafish --cache_dir /work/cache --manifest /work/MANIFEST.json
```

`magic-export-string.R --links FILE --info FILE --aliases FILE --outdir DIR [--score_floor 400] [--manifest FILE] [--label KEY] [--string_version 12.0] [--source_url_base URL]`
**works offline** from one species' STRING download files (`<taxon>.protein.links.v12.0.txt.gz`,
`.protein.info.`, `.protein.aliases.`) and writes `edges.tsv.gz` and `nodes.tsv.gz` for
`--string_db_dir`. It prints the protein, mapped-protein, kept and dropped edge counts and exits
non-zero, writing nothing, when no edge is left.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

It runs under `/bin/sh`, offline, as a non-root uid, prints the lock to standard output and
contains no single quote. `tests/checks.sh` (check `lock_matches_image`) runs this same line.
Comparisons drop lines starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-r-enrich/tests/smoke.sh           [IMAGE_REF]   # Docker; CI runs this one only
bash containers/magic-r-enrich/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer; local only
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-r-enrich:$(cat VERSION)`. Both run
`tests/checks.sh` inside the image (same isolation as described for magic-r-de) and print one
`PASS`/`FAIL` line per check: `path_without_activation`, `libraries_load`, `read_only_non_root`,
`lock_matches_image`, `thread_caps`, `graphics_headless`, `enrich_api_probe`, `data_layout`,
`genesets_schema`, `genesets_key_rules`, `genesets_validation_passes_on_valid`, `genesets_validation_fails_on_legacy`,
`genesets_validation_fails_on_biocarta`, `genesets_validation_fails_on_empty_key`,
`genesets_validation_fails_on_missing_id`, `genesets_validation_fails_on_mouse_native`,
`string_schema`, `string_helper_toy`, `string_helper_empty_fails`, `helpers_on_path`,
`genesets_helper_offline_message` (Docker only: the Apptainer run is not cut off from the
network), `no_raw_downloads_left`, `attribution_present`, `bundled_data_budget`.
Fixtures: `tests/fixtures/` (see its `README.md`). The library list to extend when a package is
added is `LIBRARIES` in `tests/checks.sh`.

Two checks need the network and are run by hand, not by the smoke scripts:
`genesets_helper_download` (a networked mouse export must reproduce the bundled
`msigdb/mouse/genesets.tsv.gz`; passed 2026-12-08, identical sha256 uncompressed and
compressed) and `lock_extend_procedure` (below).

## Rebuild procedure (adding a package)

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-r-enrich:$(cat containers/magic-r-enrich/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`).
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.

1. Choose each package to add, with one exact version from conda-forge or bioconda.
2. Add each spec, pinned (`channel::package=version`), to `environment.yml`.
3. Dry-run solve and keep the output (record only; the lock below decides what is installed):
   ```bash
   docker run --rm --network host -v "$PWD/containers/magic-r-enrich/environment.yml:/tmp/environment.yml:ro" \
     mambaorg/micromamba:2.10.0-debian13-slim micromamba create --dry-run -n solve -f /tmp/environment.yml
   ```
4. Regenerate the lock **without re-solving the existing pins** (the add-a-package procedure):
   in a throwaway container of the current image, as root, install the new specs with
   `--freeze-installed`, then print the lock with the lock export command:
   ```bash
   docker run --rm --network host -u 0 --entrypoint /bin/sh "$IMG" -c \
     'micromamba install -n base -y --freeze-installed -c conda-forge -c bioconda "<channel>::<package>=<version>" >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-r-enrich/environment.lock.txt.new
   grep -v '^[#@]' containers/magic-r-enrich/environment.lock.txt     | sort > "$S/old.sorted"
   grep -v '^[#@]' containers/magic-r-enrich/environment.lock.txt.new | sort > "$S/new.sorted"
   comm -23 "$S/old.sorted" "$S/new.sorted" | wc -l   # must be 0: no existing line changed or vanished
   comm -13 "$S/old.sorted" "$S/new.sorted"           # the added packages only
   mv containers/magic-r-enrich/environment.lock.txt.new containers/magic-r-enrich/environment.lock.txt
   ```
   If the install fails, or the first `comm` count is not 0, a new package needs an existing
   pin to move: stop. This procedure only adds packages; it never moves an existing pin.
   (Tried on 2026-12-08 on `magic-r-report` with `conda-forge::r-praise=1.0.0`: 0 lines
   changed, one line added.)
5. Add the new libraries to `LIBRARIES` in `tests/checks.sh`.
6. Rebuild without cache (host network: the default bridge has no DNS on the workstation):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-r-enrich/`
7. Run both smoke tests; all checks must pass. Then re-run the nf-test suites of the
   modules that use the image (`PATHWAY`, `GSVA`, `WGCNA`, `STRING_PPI` in `magic-modules`).

## Changes

- `1.0.0` (2026-12-08; on GHCR since 2026-12-11): first release.
- `1.0.1` (2026-12-11): `OMP_NUM_THREADS`, `OPENBLAS_NUM_THREADS` and `MKL_NUM_THREADS` set to `1`
  in the image `ENV`; `r-cowplot` 1.2.0, `r-circlize` 0.4.18 and `bioconductor-biocparallel` 1.44.0
  become direct pins of `environment.yml`. Same package set as 1.0.0: `environment.lock.txt` is
  unchanged and the package export of the image equals 1.0.0's. The six bundled tables are
  byte-identical to 1.0.0's (sha256); the two `MANIFEST.json` files differ only in `build_date`, and
  `ATTRIBUTION.md` only in its version line.
