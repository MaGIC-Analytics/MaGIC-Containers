# magic-py-sc-core

The single-cell GPU tier and kernel: quality control, doublets, integration, clustering and
annotation on RAPIDS and PyTorch, with CPU code paths that need no GPU. Image:
`ghcr.io/magic-analytics/magic-py-sc-core:1.0.0` (tag = `VERSION`), built on
`magic-py-gpu-base` 1.1.0, whose tier contract it keeps (environment, Quarto, thread caps,
read-only use under Docker and Apptainer). It registers its own Jupyter kernel and carries a few
permissively licensed reference tables under `/opt/magic/data/`. It holds **no CellTypist model
and no reference atlas**: those are given to a step as explicit paths.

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
(check `base_lines_unchanged`). Some added packages also install a file at a path a base
package owns (docrep and cuda-sanitizer-api put a `LICENSE` at the root of the environment,
which would replace the base's CUDA licence there); `base_files.py` puts every such file back
after the install and fails the build if it finds one it did not save.

## Packages

conda packages: `environment.lock.txt`, 435 lines (242 of the base, 193 added), every one
pinned by URL and md5, from conda-forge, rapidsai and bioconda; `environment.yml` holds the
direct specs, each pinned. The image installs from the lock, never from `environment.yml`.

| Package | Version | Channel or source |
|---|---|---|
| RAPIDS: `cudf`, `cuml`, `cugraph`, `cuvs` (with `rmm`, `pylibraft`, `ucxx`) | 26.12.00, CUDA 12 builds | rapidsai |
| `rapids-singlecell-cu12` | 0.18.1 | PyPI wheel |
| `scanpy` | 1.12.5 (rapids-singlecell 0.18.1 does not import with scanpy 1.13) | conda-forge |
| `anndata`, `numpy`, `pandas` | 0.14.0, 2.4.6, 3.0.6 (from the base) | conda-forge |
| `scvi-tools` | 1.5.3 | conda-forge |
| `scib-metrics` | 0.6.3, on CPU `jax`/`jaxlib` 0.12.1 and `chex` 0.1.92 | PyPI wheels |
| `celltypist` | 1.7.1 | bioconda |
| `doubletdetection` | 4.3.0.post1 | PyPI wheel |
| `scrublet`, `harmonypy`, `phenograph`, `cosg` | 0.2.3, 2.1.0, 1.5.7, 1.2.1 | bioconda |
| `mudata`, `muon` | 0.4.2, 0.2.2 | conda-forge |
| `leidenalg`, `python-igraph` | 0.12.0, 1.0.0 | conda-forge |
| `plotly`, `itables`, `seaborn` | 7.2.0, 2.9.2, 0.13.2 | conda-forge |
| `scikit-misc` | 0.5.3 | PyPI wheel |
| `pytorch`, `cupy` | 2.14.1 (CUDA 12.9), 14.2.0 (from the base) | conda-forge |

### PyPI-only packages

`requirements.pip.lock.txt` pins seven wheels by sha256; the build installs them with
`pip install --no-deps --require-hashes --only-binary=:all:` after the conda layer, so every
dependency comes from the conda lock. Why each is from PyPI:

| Package | Reason |
|---|---|
| `rapids-singlecell-cu12` 0.18.1, `scib-metrics` 0.6.3 | not on conda in these versions |
| `jax`, `jaxlib` 0.12.1, `chex` 0.1.92 | conda-forge's CPU `jaxlib` needs `onednn-cpu-threadpool`, which conflicts with the base's `onednn` (from PyTorch); the PyPI wheels are CPU JAX with no CUDA plugin |
| `doubletdetection` 4.3.0.post1 | bioconda's build requires `louvain`, which has no Python 3.13 build |
| `scikit-misc` 0.5.3 | conda-forge's build records its version as `0.0.0`, which fails rapids-singlecell's requirement |

`pip check` cannot pass as it is with RAPIDS from conda: the RAPIDS Python packages declare the
PyPI wheel names of their native libraries (`libcudf`, `librmm`, `cupy-cuda12x`, ...), which
conda packages provide without Python metadata. `tests/pip_check_filtered.py` runs `pip check`
and accepts exactly the 17 lines of an explicit map (requiring package and wheel name, nine wheel
names in all) to the conda package that provides each, asserts that each of those conda
packages is in the lock and installed, and fails on any other line. The build and the smoke test
both run it.

## CUDA, GPUs and imports without a device

The CUDA 12.9 runtime libraries are conda packages; only the driver comes from the host
(`docker run --gpus`, `apptainer exec --nv`). PyTorch carries kernels for `sm_50 sm_60 sm_70
sm_75 sm_80 sm_86 sm_90 sm_100 sm_120` and PTX for `compute_120` (A100 `sm_80`, RTX 5080
`sm_120`; an L40S, compute capability 8.9, runs the `sm_86` kernels).

Every module imports with no GPU and no driver library in the container: the libraries of
`LIBRARIES` in `tests/checks.sh` and the RAPIDS modules (`rapids_singlecell`, `cudf`, `cuml`,
`rmm`, `cugraph`, `cuvs`, `pylibraft`). The RAPIDS modules locate the driver only at first use
and then raise an ordinary Python exception (`CUDARuntimeError`, or cuda-pathfinder's
`DynamicLibNotFoundError` for cudf and cugraph), which a GPU branch can catch. Notebook code
imports them only inside GPU branches. scib-metrics runs on CPU JAX.

## Jupyter kernel

Kernelspec `magic-py-sc-core`, display name "MaGIC Python scRNA-seq (magic-py-sc-core)", in
`/opt/conda/share/jupyter/kernels/magic-py-sc-core/` (where the base registers its own); argv
`/opt/conda/bin/python`. The inherited `magic-py-gpu-base` kernelspec is removed.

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
`import scanpy` fails (numba cannot cache its compiled functions), `import celltypist` fails (it
creates `~/.celltypist`), and CuPy (imported by anndata) cannot create its kernel cache. A
caller therefore exports four writable folders, for example below the task directory:

```bash
export NUMBA_CACHE_DIR="$PWD/.numba"
export CELLTYPIST_FOLDER="$PWD/.celltypist"
export MPLCONFIGDIR="$PWD/.mpl"
export CUPY_CACHE_DIR="$PWD/.cupy"
```

A step that renders a page also sets `HOME`, `TMPDIR` and the XDG folders to its directory, as
the base's README describes. The smoke tests run with exactly these set; check
`caller_cache_variables` imports everything and runs scanpy with `HOME` unwritable and only the
four variables.

## Bundled data

Under `/opt/magic/data/`: `MANIFEST.json` lists every file with its sha256 and size, and for
every item its version, licence and source URLs with the sha256 and size the build verified;
`ATTRIBUTION.md` quotes the licence of each item, with citations and changes.

| Path | Content | Source, licence |
|---|---|---|
| `cell_ontology/cl-basic.obo` | Cell Ontology release 2025-10-16, unchanged | CL, CC BY 4.0 |
| `cell_ontology/hra_crosswalks/*-crosswalk.csv` | Human Reference Atlas crosswalks of CellTypist (v1.4), Azimuth (v1.4), pan-human Azimuth (v1.3) and popV (v1.5) labels to CL, unchanged | HRA, CC BY 4.0 |
| `cell_ontology/cl_mapping.tsv.gz` | label-to-Cell-Ontology mapping table, derived (2,787 rows) | from the two above |
| `cell_cycle/cell_cycle_genes.tsv` | S and G2M genes, human (43 + 54) and mouse (43 + 55), derived | Seurat `cc.genes.updated.2019`, MIT; mouse through HCOP |
| `orthologues/human_mouse_hcop_fifteen_column.txt.gz` | HCOP human-mouse orthologue table, unchanged | HGNC, CC0 1.0 |

`bundled_data/sources.tsv` pins every downloaded file by URL, sha256 and size;
`bundled_data/build_data.py` downloads and checks them in a build stage, derives the tables and
writes `MANIFEST.json`; downloads stay in that stage. `bundled_data/rdata_reader.py` reads the
R data file with the Python standard library. The derived files are written reproducibly
(sorted rows, gzip without a time stamp).

Rules of the derived tables:

- **`cl_mapping.tsv.gz`**: one row per data row of the four crosswalks; columns `tool`
  (`celltypist`, `azimuth`, `pan_human_azimuth`, `popv`), `crosswalk_version`, `organ_level`,
  `organ_id`, `label`, `label_id`, `cl_id`, `cl_name`, `cl_match` (SKOS match type),
  `crosswalk_cl_label`, `cl_status`, `label_cl_ids`.
  - No crosswalk overrides another: rows are keyed by tool, organ level and label, so a label
    that two tools use keeps a row for each, and every published row is kept.
  - `cl_name` is the term's name in the bundled CL release (the crosswalk's own `CL_Label`, which
    may carry a qualifier such as "non-classical monocyte:C1", is kept as `crosswalk_cl_label`).
  - `cl_status`: `ok`; `obsolete` (the term is obsolete in the release); `not_in_release`; or
    `no_cl_term` when the crosswalk gives no CL ID, in which case `cl_id` and `cl_name` are
    empty. In these releases every row is `ok`.
  - `label_cl_ids`: how many distinct CL IDs the label has across all organ levels of its tool
    (1 means the label alone determines the term; several means the organ level decides, as in
    35 labels of three tools).
  - **One label may therefore carry several CL terms.** A consumer must pick exactly one row per
    tool and label (for example by the organ level of the model used) before joining the table
    to cells; a join on tool and label alone duplicates the cells of those labels.
- **`cell_cycle_genes.tsv`**: columns `species`, `phase` (`S`, `G2M`), `gene`, `human_gene`.
  Human rows are Seurat's lists in their order. Mouse rows are the HCOP orthologues of each
  human gene by the rule of decoupler's `translate()`: orthologues supported by at least 3
  HCOP resources; a human gene with more than 5 such orthologues is dropped; every remaining
  orthologue is kept. All 97 human genes map; CKS1B maps to two mouse genes (Cks1b, Cks1brt).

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
bash containers/magic-py-sc-core/tests/smoke.sh                  [IMAGE_REF]   # Docker, no GPU; CI runs this one only
MAGIC_SMOKE_GPU=1 bash containers/magic-py-sc-core/tests/smoke.sh          [IMAGE_REF]   # Docker with --gpus all
MAGIC_SMOKE_GPU=0 bash containers/magic-py-sc-core/tests/smoke_apptainer.sh [IMAGE_REF]  # host Apptainer, no --nv
bash containers/magic-py-sc-core/tests/smoke_apptainer.sh                  [IMAGE_REF]   # host Apptainer, --nv when nvidia-smi -L works
```

Both scripts run `tests/checks.sh` in the image with no network, a read-only root file system,
the caller's uid and a fresh scratch directory, and print one `PASS`/`FAIL` line per check:

| Check | What it proves |
|---|---|
| `base_digest_pinned` (smoke.sh, on the host) | the image records the base's registry digest |
| `path_without_activation` | tools on `PATH`, `CONDA_PREFIX`, Python 3.13 from an empty environment |
| `libraries_load` | every module of `LIBRARIES` imports, with no network attempt; versions; torch CUDA 12.9 with `sm_80 sm_86 sm_120`; CuPy on CUDA 12.9; scanpy 1.12.5, anndata 0.14.0; JAX sees only the CPU |
| `read_only_non_root` | non-root; `/opt` not writable, world-readable, root-owned (Docker) |
| `caller_cache_variables` | with `HOME` unwritable and only the four cache variables: every module imports, Matplotlib draws, scanpy runs PCA, neighbours and Leiden; the note lists the imports that fail without them |
| `lock_matches_image` | the installed conda packages equal `environment.lock.txt` |
| `base_lines_unchanged` | the base's 242 lines are the first block of the lock and are installed unchanged |
| `pip_lock_matches_image`, `pip_check`, `pip_entry_points` | pip installed exactly the pinned wheels; the filtered `pip check`; every entry point and top-level module of them loads |
| `quarto_version`, `thread_caps`, `user_site_blocked` | as in the base |
| `kernelspec_registered`, `kernel_executes` | this image's kernelspec, the base's removed; the kernel starts and imports scanpy |
| `anndata_roundtrip` | an `.h5ad` with nullable strings and Booleans, categoricals, layers, `obsm` and `uns` reads back with equal values |
| `driverless_imports` | no driver library in the container (`find`, `ldconfig -p`, `dlopen`); each RAPIDS module imports and fails only at first use with a Python exception; torch sees no device |
| `celltypist_offline` | no CellTypist model (a pickled dict with `Model`, `Scaler_`, `description`) anywhere in the image; `celltypist.train()` on a synthetic matrix, then `annotate(model=<path>)`, with no network attempt; the trained model is recognised by the same test |
| `bundled_data` | `/opt/magic/data` equals `MANIFEST.json`; every source sha256 is quoted in `ATTRIBUTION.md`; the derived tables follow their rules |
| `quarto_render_offline`, `quarto_render_stage_style` | see "Pages with plotly and itables" |
| `gpu` | without a GPU: torch sees none. With one (`tests/gpu_check.py`): device count with `CUDA_VISIBLE_DEVICES=0` from CuPy and PyTorch, `torch.cuda.get_arch_list()`, a CuPy kernel and a PyTorch matrix product, rapids-singlecell PCA and neighbours, a three-epoch scVI model |

## Measured

Build of 1.0.0 on an x86_64 workstation (`docker build --network=host`, default builder):
about 100 s with the package downloads. Image 16.59 GB (`docker image inspect`), of which
5.38 GB is added to the base's 11.21 GB (conda layer 4.94 GB, PyPI layer 0.43 GB, data 6.7 MB).

## Rebuild procedure

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-py-sc-core:$(cat containers/magic-py-sc-core/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`). A tag that has been
published is never rebuilt in place: bump `VERSION` first if it was.

1. Change the pins in `environment.yml` (one exact version each). The base's lines may not
   move: a package that needs another version of a base package needs a new base version.
2. Solve on top of the base without moving its packages, in a throwaway container of the base
   image, and export the lock (`CONDA_OVERRIDE_ARCHSPEC=x86_64` keeps the solve independent of
   the solving machine's CPU):
   ```bash
   docker run --rm --network host -u 0 -e CONDA_OVERRIDE_CUDA=12.9 -e CONDA_OVERRIDE_ARCHSPEC=x86_64 \
     -v "$PWD/containers/magic-py-sc-core/environment.yml:/env/environment.yml:ro" \
     --entrypoint /bin/bash ghcr.io/magic-analytics/magic-py-gpu-base:1.1.0 -c \
     'micromamba install -y -n base --freeze-installed --strict-channel-priority \
        -c rapidsai -c conda-forge -c bioconda -f /env/environment.yml >/dev/null &&
      micromamba env export -p /opt/conda --explicit --md5' > "$S/export.txt"
   ```
   Then write `environment.lock.txt` as: the four header lines and the 242 package lines of the
   base's `environment.lock.txt`, unchanged and in its order, followed by the lines of
   `$S/export.txt` that are not base lines. `comm -23 <(base lines sorted) <(export sorted)` must
   be empty: a base line that is missing from the export has moved, and that is a stop.
3. Update `requirements.pip.lock.txt` (one `name==version --hash=sha256:...` per wheel) and the
   map in `tests/pip_check_filtered.py` if the RAPIDS version changes.
4. Rebuild without cache: `docker build --no-cache --network=host -t "$IMG" containers/magic-py-sc-core/` (the base is pulled by its digest)
   (on a machine whose build steps cannot resolve host names, add `--add-host <name>:<address>`
   for conda.anaconda.org, pypi.org, files.pythonhosted.org and the data hosts of
   `bundled_data/sources.tsv`; every file is pinned by checksum, so the content is the same).
5. Run the Docker smoke test with and without `MAGIC_SMOKE_GPU=1` and the Apptainer smoke test;
   all checks must pass.

To update a bundled item, change its line in `bundled_data/sources.tsv` (URL, sha256, size) and
its entry in `ATTRIBUTION.md`, and rebuild.
