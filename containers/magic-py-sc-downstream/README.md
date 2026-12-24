# magic-py-sc-downstream

The single-cell downstream tier and kernel: pathway and transcription-factor activities,
cell-cell communication, RNA velocity and fate mapping, copy-number inference and immune
receptor (VDJ) analysis. Image: `ghcr.io/magic-analytics/magic-py-sc-downstream:1.0.0`
(tag = `VERSION`), built on `magic-py-gpu-base` 1.1.0, whose tier contract it keeps
(environment, Quarto, thread caps, read-only use under Docker and Apptainer). No RAPIDS. It
registers its own Jupyter kernel and carries permissively licensed reference tables under
`/opt/magic/data/`.

## Base image

`FROM ghcr.io/magic-analytics/magic-py-gpu-base:1.1.0@sha256:7a5aaeacc8675533b27079a29430b2a239cd640f0f8e07899547d2b33b25c01b`, pinned
by tag and by registry digest. The Dockerfile takes the digest from the default of
`ARG MAGIC_BASE_DIGEST` and records it in the label `org.opencontainers.image.base.digest`;
`tests/smoke.sh` fails its first check, `base_digest_pinned`, when the label holds no `sha256:`
digest (`MAGIC_ALLOW_UNPINNED_BASE=1` turns that failure into a note, for a local build against
an unpublished base; CI does not set it). A new base version means a new digest here, a rebuild
and a new `VERSION`.

Every package line of the base is installed unchanged: `environment.lock.txt` starts with the
base's 242 lines, the build compares them with the base image's environment before it installs
anything and stops on any difference, and it installs only the lines that follow. The build
records the base's lines as found in the base image in `/opt/magic/base-environment.lock.txt`
(check `base_lines_unchanged`). An added package (docrep) also installs a `LICENSE` at the root
of the environment, where the base keeps its CUDA licence; `base_files.py` puts every such
file back after the install and fails the build if it finds one it did not save.

Its `.h5ad` files are read and written with the base's anndata 0.14.0, the same as in
`magic-py-sc-core`.

## Packages

conda packages: `environment.lock.txt`, 385 lines (242 of the base, 143 added), every one
pinned by URL and md5, from conda-forge and bioconda; `environment.yml` holds the direct specs,
each pinned. The image installs from the lock, never from `environment.yml`.

| Package | Version | Channel or source |
|---|---|---|
| `decoupler` | 2.3.1 | PyPI wheel |
| `liana` (LIANA+) | 2.1.2 | PyPI wheel |
| `scvelo` | 0.3.4 | conda-forge |
| `cellrank`, `pygpcca` | 2.4.0, 1.1.1 | PyPI wheels |
| `infercnvpy` | 0.7.0 | PyPI wheel |
| `scirpy` | 0.26.1 | PyPI wheel |
| `sc-dandelion` | 1.0.2 | PyPI wheel |
| `igblast`, `blast` | 1.22.0, 2.17.0 | bioconda |
| `airr`, `changeo`, `presto` | 2.0.0, 1.3.5, 0.7.9 | PyPI source archives |
| `scanpy` | 1.12.5 (infercnvpy needs scanpy below 1.13) | conda-forge |
| `anndata`, `numpy`, `pandas` | 0.14.0, 2.4.6, 3.0.6 (from the base) | conda-forge |
| `plotly`, `itables`, `seaborn` | 7.2.0, 2.9.2, 0.13.2 | conda-forge |
| `pytorch`, `cupy` | 2.14.1 (CUDA 12.9), 14.2.0 (from the base) | conda-forge |

### PyPI-only packages

`requirements.pip.lock.txt` pins 14 distributions by sha256; the build installs them with
`pip install --no-deps --require-hashes --no-build-isolation --only-binary=:all:
--no-binary=airr,changeo,presto,pyllist,distance` after the conda layer, so every dependency
comes from the conda lock, and the five pure-Python source archives (PyPI has no wheel for them)
are built with the conda layer's setuptools, without fetching a build tool. The build fails
unless `pip check` finds no broken requirement; the smoke test runs it again. Why each is from
PyPI:

| Package | Reason |
|---|---|
| `decoupler` 2.3.1, `liana` 2.1.2 | bioconda has only older major versions (1.5.0, 2.0.0); bioconda's liana pulls squidpy, whose pyarrow conflicts with the base |
| `infercnvpy` 0.7.0, `sc-dandelion` 1.0.2, `packcircles` 0.14, `pyllist` 0.3 | not on conda in these versions |
| `cellrank` 2.4.0, `pygpcca` 1.1.1 | conda-forge's pygpcca requires petsc, which needs an MPI build of hdf5 (the base has the non-MPI build) |
| `scirpy` 0.26.1, `airr` 2.0.0, `changeo` 1.3.5, `presto` 0.7.9 | bioconda's airr caps setuptools below 78 (the base has 84.2.1); the cap is stale metadata, the PyPI packages install with no cap |
| `distance` 0.1.3, `pybiomart` 0.2.0 | the conda packages carry Python 2 wheel tags, which `pip check` rejects |

## GPUs and imports without a device

No package of this image needs a GPU. Every module imports with no GPU and no driver library in
the container (checks `libraries_load` and `no_driver_library`). The base's CuPy and PyTorch
stay usable with a GPU (`docker run --gpus`, `apptainer exec --nv`; PyTorch carries kernels for
`sm_50 sm_60 sm_70 sm_75 sm_80 sm_86 sm_90 sm_100 sm_120`).

## Jupyter kernel

Kernelspec `magic-py-sc-downstream`, display name "MaGIC Python scRNA-seq downstream
(magic-py-sc-downstream)", in `/opt/conda/share/jupyter/kernels/magic-py-sc-downstream/`
(where the base registers its own); argv `/opt/conda/bin/python`. The inherited
`magic-py-gpu-base` kernelspec is removed.

## Environment contract

- ENV is the base's, unchanged: `PATH=/opt/quarto/bin:/opt/conda/bin:...`,
  `CONDA_PREFIX=/opt/conda`, `PYTHONNOUSERSITE=1`, `OMP_NUM_THREADS=1`,
  `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`, `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
  `ENTRYPOINT` is empty; `CMD ["/bin/bash"]`; default user `mambauser`; runs under any uid.
- Everything under `/opt` is owned by root, world-readable and not world-writable. Only the
  files this image adds were given that ownership and mode; the base's files are untouched.
- No package cache, downloaded archive or lock file in any layer.
- **The image sets no cache folder variable.**

### What a caller exports

With a read-only or missing home (`apptainer exec --no-home`, a container user without a home),
`import scanpy` and `import decoupler` fail (numba cannot cache its compiled functions), and so
does everything that imports scanpy (liana, scvelo, cellrank, infercnvpy, scirpy, dandelion);
CuPy (imported by anndata) cannot create its kernel cache. A caller therefore exports writable
folders, for example below the task directory:

```bash
export NUMBA_CACHE_DIR="$PWD/.numba"
export MPLCONFIGDIR="$PWD/.mpl"
export CUPY_CACHE_DIR="$PWD/.cupy"
export CELLTYPIST_FOLDER="$PWD/.celltypist"   # no effect here (no CellTypist); a step exports the same four for every Python tier
```

A step that renders a page also sets `HOME`, `TMPDIR` and the XDG folders to its directory, as
the base's README describes. Dandelion and IgBLAST read `IGDATA` (IgBLAST's
`/opt/conda/share/igblast`), `GERMLINE` and `BLASTDB` when a step sets them; the image sets
none of them.

## Bundled data

Under `/opt/magic/data/`: `MANIFEST.json` lists every file with its sha256 and size, and for
every item its version, licence and source URLs with the sha256 and size the build verified;
`ATTRIBUTION.md` quotes the licence of each item, with citations and changes.

| Path | Content | Source, licence |
|---|---|---|
| `progeny/progeny_human.tsv.gz`, `progeny/progeny_mouse.tsv.gz` | PROGENy full models, 14 pathways (274,143 and 219,067 rows), derived; `progeny/LICENSE-Apache-2.0.txt` | PROGENy 1.17.3, Apache 2.0 |
| `collectri/CollecTRI_regulons.csv` | CollecTRI regulons, human, unchanged (43,175 rows) | Zenodo 8192729 v2.0, CC BY 4.0 (constituents in `ATTRIBUTION.md`) |
| `msigdb/msigdb_hallmark_human.tsv.gz`, `msigdb/msigdb_hallmark_mouse.tsv.gz` | MSigDB 2026.1 hallmark sets H (human) and MH (mouse), 50 sets each (7,331 and 7,193 rows), derived | MSigDB, CC BY 4.0 |
| `ogrdb/human/*.fasta`, `ogrdb/mouse/*.fasta`, `ogrdb/licence.txt` | AIRR Community germline sets (OGRDB): human IGH V/D/J, IGK V/J, IGL V/J, IGHC; 45 mouse sets; gapped and ungapped FASTA, unchanged | OGRDB, CC0 1.0 |
| `orthologues/human_mouse_hcop_fifteen_column.txt.gz` | HCOP human-mouse orthologue table, unchanged | HGNC, CC0 1.0 |

**Coverage of the germline sets.** They hold immunoglobulin loci only; OGRDB has no T-cell
receptor set for any species, and no light-chain constant region (nor any mouse constant
region). Without the separately staged IMGT sets, Dandelion can annotate B-cell receptor contigs
(human, and mouse for the strains with sets) and assign the heavy-chain isotype for human only;
it cannot annotate T-cell receptor contigs. Details in `ATTRIBUTION.md`, section 4.

**Left as the packages install them** (not under `/opt/magic/data/`, described in
`ATTRIBUTION.md`): IgBLAST's annotation files in `/opt/conda/share/igblast/` (bioconda
`igblast` 1.22.0), and LIANA+'s resource file
`/opt/conda/lib/python3.13/site-packages/liana/resource/omni_resource.csv` (2,004,367 bytes,
sha256 `65e46a428818c0600de66c1574c94ff2f5dc80859998321c03a956d330dd67fb`), which includes
resources under non-commercial licences; they are named in `ATTRIBUTION.md`, section 7.

`bundled_data/sources.tsv` pins every downloaded file by URL, sha256 and size;
`bundled_data/build_data.py` downloads and checks them in a build stage, derives the tables and
writes `MANIFEST.json`; downloads stay in that stage, the MSigDB archive among them: only the two
hallmark tables are written from it, and the archive is deleted in the same step and is in no
layer of the image (check `restricted_gene_sets_absent`). `bundled_data/rdata_reader.py` reads
the R data files with the Python standard library. The derived files are written reproducibly
(sorted rows, gzip without a time stamp).

Rules of the derived tables:

- **PROGENy**: the full model of each species, every gene of every pathway, nothing filtered,
  in decoupler's column names: `source` (pathway), `target` (gene), `weight`, `padj` (the
  model's `p.value`). decoupler's `progeny()` keeps `padj < 0.05` by default (all genes, no top
  limit); apply that filter at use for the same network:
  `net = pd.read_csv(".../progeny_human.tsv.gz", sep="\t").query("padj < 0.05")`.
- **Hallmark**: only the collections H and MH, one row per set and gene, columns `gs_name`,
  `gs_id`, `gene_symbol`, `ncbi_gene`, `ensembl_gene`, as published (set names keep the
  `HALLMARK_` prefix). The mouse table is Mouse MSigDB's MH collection, not a mapping of H.
- **CollecTRI, HCOP, OGRDB**: unchanged. CollecTRI is human; a mouse network is made at use with
  decoupler's `translate()` rule and the bundled HCOP table.

## Pages with plotly and itables

Both render offline through this image's kernel (checks `quarto_render_offline` and
`quarto_render_stage_style`), with plotly.js and the itables DataTables bundle inline:

- Written into the page as raw HTML (a Markdown output holding a raw HTML block:
  `fig.to_html(include_plotlyjs=True, include_mathjax=False, full_html=False)`, and the HTML that
  itables' `init_notebook_mode(connected=False)` and `show()` display), the page names no remote
  script or style sheet (`tests/smoke.qmd`).
- Written as a stage notebook does (`fig.show()` with `plotly-connected: false`, itables
  `show()` in offline mode, `tests/smoke_stage.qmd`), Quarto 1.11.9 adds RequireJS and jQuery
  script tags from `cdn.jsdelivr.net` for any HTML output, and plotly's notebook renderer adds a
  MathJax tag from `cdnjs.cloudflare.com`. Nothing is fetched while rendering; these three tags
  are left in the page for the report assembly to replace or drop.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

`tests/checks.sh` (check `lock_matches_image`) runs this same line. Comparisons drop lines
starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-py-sc-downstream/tests/smoke.sh                  [IMAGE_REF]   # Docker, no GPU; CI runs this one only
MAGIC_SMOKE_GPU=1 bash containers/magic-py-sc-downstream/tests/smoke.sh          [IMAGE_REF]   # Docker with --gpus all
MAGIC_SMOKE_GPU=0 bash containers/magic-py-sc-downstream/tests/smoke_apptainer.sh [IMAGE_REF]  # host Apptainer, no --nv
bash containers/magic-py-sc-downstream/tests/smoke_apptainer.sh                  [IMAGE_REF]   # host Apptainer, --nv when nvidia-smi -L works
```

Both scripts run `tests/checks.sh` in the image with no network, a read-only root file system,
the caller's uid and a fresh scratch directory, and print one `PASS`/`FAIL` line per check:

| Check | What it proves |
|---|---|
| `base_digest_pinned` (smoke.sh, on the host) | the image records the base's registry digest |
| `path_without_activation` | tools on `PATH`, `CONDA_PREFIX`, Python 3.13 from an empty environment |
| `libraries_load` | every module of `LIBRARIES` imports, with no network attempt; versions; torch CUDA 12.9 with `sm_80 sm_86 sm_120`; scanpy 1.12.5, anndata 0.14.0; no RAPIDS and no CellTypist installed |
| `read_only_non_root` | non-root; `/opt` not writable, world-readable, root-owned (Docker) |
| `caller_cache_variables` | with `HOME` unwritable and only the cache variables: every module imports, Matplotlib draws, scanpy runs PCA, neighbours and Leiden; the note lists the imports that fail without them |
| `lock_matches_image` | the installed conda packages equal `environment.lock.txt` |
| `base_lines_unchanged` | the base's 242 lines are the first block of the lock and are installed unchanged |
| `pip_lock_matches_image`, `pip_check`, `pip_entry_points` | pip installed exactly the pins; `pip check` finds no broken requirement; every entry point and top-level module of them loads |
| `quarto_version`, `thread_caps`, `user_site_blocked` | as in the base |
| `kernelspec_registered`, `kernel_executes` | this image's kernelspec, the base's removed; the kernel starts and imports scanpy |
| `anndata_roundtrip` | an `.h5ad` with nullable strings and Booleans, categoricals, layers, `obsm` and `uns` reads back with equal values |
| `no_driver_library` | no driver library in the container (`find`, `ldconfig -p`, `dlopen`), so the imports above did not pass for the wrong reason |
| `no_celltypist_model` | no CellTypist model anywhere in the image |
| `bundled_data` | `/opt/magic/data` equals `MANIFEST.json`; every source sha256 is quoted in `ATTRIBUTION.md`; the tables follow their rules; the germline sets hold IGH, IGK and IGL only |
| `restricted_gene_sets_absent` | no `CP:KEGG_LEGACY` or `CP:BIOCARTA` code, BioCarta set name or KEGG legacy set name in any file of the image, and no MSigDB archive |
| `liana_resource` | LIANA+'s resource file is unchanged, its resources are all listed in `ATTRIBUTION.md`, the consensus loads offline |
| `decoupler_bundled_networks` | decoupler `ulm` runs offline with the bundled PROGENy, CollecTRI and hallmark networks |
| `igblast_ogrdb_offline` | igblastn, blastn, makeblastdb, AssignGenes.py and MakeDb.py run; IgBLAST with a database made from the bundled human IGH set calls the V gene of a query built from it |
| `quarto_render_offline`, `quarto_render_stage_style` | see "Pages with plotly and itables" |
| `gpu` | without a GPU: torch sees none. With one (`tests/gpu_check.py`): device count with `CUDA_VISIBLE_DEVICES=0` from CuPy and PyTorch, `torch.cuda.get_arch_list()`, a CuPy kernel and a PyTorch matrix product |

## Measured

Build of 1.0.0 on an x86_64 workstation (`docker build --network=host`, default builder):
about 90 s with the package downloads. Image 13.21 GB (`docker image inspect`), of which
2.00 GB is added to the base's 11.21 GB (conda layer 1.95 GB, PyPI layer 33 MB, data 21 MB).

## Rebuild procedure

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-py-sc-downstream:$(cat containers/magic-py-sc-downstream/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`). A tag that has been
published is never rebuilt in place: bump `VERSION` first if it was.

1. Change the pins in `environment.yml` (one exact version each). The base's lines may not
   move: a package that needs another version of a base package needs a new base version.
2. Solve on top of the base without moving its packages, in a throwaway container of the base
   image, and export the lock (`CONDA_OVERRIDE_ARCHSPEC=x86_64` keeps the solve independent of
   the solving machine's CPU; awkward-cpp depends on the microarchitecture marker package):
   ```bash
   docker run --rm --network host -u 0 -e CONDA_OVERRIDE_CUDA=12.9 -e CONDA_OVERRIDE_ARCHSPEC=x86_64 \
     -v "$PWD/containers/magic-py-sc-downstream/environment.yml:/env/environment.yml:ro" \
     --entrypoint /bin/bash ghcr.io/magic-analytics/magic-py-gpu-base:1.1.0 -c \
     'micromamba install -y -n base --freeze-installed --strict-channel-priority \
        -c conda-forge -c bioconda -f /env/environment.yml >/dev/null &&
      micromamba env export -p /opt/conda --explicit --md5' > "$S/export.txt"
   ```
   Then write `environment.lock.txt` as: the four header lines and the 242 package lines of the
   base's `environment.lock.txt`, unchanged and in its order, followed by the lines of
   `$S/export.txt` that are not base lines. `comm -23 <(base lines sorted) <(export sorted)` must
   be empty: a base line that is missing from the export has moved, and that is a stop.
3. Update `requirements.pip.lock.txt` (one `name==version --hash=sha256:...` per file; a source
   archive also goes into the `--no-binary` list of the Dockerfile).
4. Rebuild without cache: `docker build --no-cache --network=host -t "$IMG" containers/magic-py-sc-downstream/` (the base is pulled by its digest)
   (on a machine whose build steps cannot resolve host names, add `--add-host <name>:<address>`
   for conda.anaconda.org, pypi.org, files.pythonhosted.org and the data hosts of
   `bundled_data/sources.tsv`; every file is pinned by checksum, so the content is the same).
5. Run the Docker smoke test with and without `MAGIC_SMOKE_GPU=1` and the Apptainer smoke test;
   all checks must pass.

To update a bundled item, change its lines in `bundled_data/sources.tsv` (URL, sha256, size)
and its entry in `ATTRIBUTION.md`, and rebuild.
