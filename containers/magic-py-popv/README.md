# magic-py-popv

popV 0.6.1 (cell-type annotation by a vote of several methods over a pretrained reference
model) on Python 3.12, with the CPU-only TensorFlow 2.17.1 (for OnClass) and PyTorch 2.14.1
built for CUDA 12.9 (for scVI and scANVI). A tool image for pipeline steps: no Jupyter kernel of
its own, no Quarto. Image: `ghcr.io/magic-analytics/magic-py-popv:1.0.0` (tag = `VERSION`).

**The image holds software only: no popV model and no ontology file.** Models and popV's three
ontology files are staged outside the image and given to popV by path (section "Calling popV
offline"); the check `no_model_or_ontology` asserts that none is inside.

## Packages

Direct dependencies (`environment.yml`), with the exact builds installed from
`environment.lock.txt` (365 conda packages, every one pinned by URL and md5; conda-forge and
bioconda), then 10 PyPI wheels from `requirements.pip.lock.txt`.

| package | version | from |
|---|---|---|
| `python` | 3.12.16 | conda-forge |
| `popv` | 0.6.1 | PyPI |
| `scvi-tools` | 1.5.3 | PyPI |
| `tensorflow-cpu` | 2.17.1 (CPU-only build; no CUDA library) | PyPI |
| `pytorch` | 2.14.1 `cuda129_mkl_py312_h0509a7e_300` | conda-forge |
| `anndata` | 0.12.19 | conda-forge |
| `scanpy` | 1.11.5 | conda-forge |
| `pynndescent` | 0.5.13 | conda-forge |
| `numpy` | 1.26.4 | conda-forge |
| `pandas` | 2.3.3 | conda-forge |
| `scikit-learn` | 1.7.2 | conda-forge |
| `celltypist` | 1.7.1 | bioconda |
| `xgboost` | 3.4.2 `cuda129` | conda-forge |
| `procps-ng` | 4.0.8 (`ps`, needed by Nextflow's task wrapper) | conda-forge |

Why these versions:

- **Python 3.12 and TensorFlow below 2.18.** popV declares `tensorflow<2.18`, and TensorFlow
  2.17 has no Python 3.13 build. The conda-forge CPU builds of TensorFlow below 2.18 pin
  `libabseil` and `libprotobuf` of 2024, which no CUDA 12.9 PyTorch accepts, so TensorFlow
  comes from PyPI as the `tensorflow-cpu` wheel (it bundles its C++ libraries).
- **numpy below 2** (TensorFlow 2.17). That holds anndata at 0.12.19, scanpy at 1.11.5, pandas at
  2.3.3 and `umap-learn` at 0.5.12. An `.h5ad` written by anndata 0.14 (the tier images) is read
  here with equal values (check `h5ad_crossing`).
- **`pynndescent` 0.5.13.** pynndescent 0.8 returns its k-nearest-neighbour matrix as a
  `scipy.sparse.csr_array`, which scanpy 1.11 cannot use (`getnnz`): every neighbour graph
  above about 8,000 cells would fail, and with it popV's `inference` mode.
- **No conda `protobuf`.** conda `protobuf` is linked to the `libprotobuf` that libtorch needs,
  and TensorFlow 2.17 declares `protobuf<5`; `protobuf` 4.25.9, `tensorboard` 2.17.1 and
  `scvi-tools` 1.5.3 (which would pull conda `tensorboard`) therefore come from PyPI.
- `setuptools` 81 (tensorboard imports `pkg_resources`), `pydantic-settings` and
  `python-dotenv` (the settings extra of `scverse-misc` that mudata 0.4 imports), `cython`
  (declared by bbknn).

### PyPI packages and why each is not from conda

| wheel | version | reason |
|---|---|---|
| `popv` | 0.6.1 | no conda package |
| `OnClass` | 1.3 | no conda package (popV's OnClass method) |
| `huggingface` | 0.0.1 | no conda package (declared by popV) |
| `scvi-tools` | 1.5.3 | the conda package pulls conda `tensorboard` and `protobuf` (above) |
| `tensorflow-cpu` | 2.17.1 | conda builds below 2.18 conflict with CUDA 12.9 PyTorch (above) |
| `tensorboard` | 2.17.1 | conda's pulls conda `protobuf` |
| `protobuf` | 4.25.9 | TensorFlow 2.17 needs `<5`; conda's is linked to a newer `libprotobuf` |
| `libclang` | 18.1.1 | declared by `tensorflow-cpu`; no conda package registers this distribution |
| `scikit-misc` | 0.5.3 | conda-forge's records version `0.0.0` |
| `faiss-cpu` | 1.16.1 | conda's `faiss-cpu` registers no `faiss-cpu` distribution |

All ten are wheels: pip builds nothing (`--only-binary=:all:`), installs with `--no-deps
--require-hashes`, and every dependency comes from the conda layer.

**`pip check` is filtered through a map with one entry.** popV declares `tensorflow<2.18`; the
installed distribution is `tensorflow-cpu` (the same `tensorflow` modules without CUDA), so
`pip check` reports `popv 0.6.1 requires tensorflow, which is not installed`.
`tests/pip_check_filtered.py` accepts exactly that line, and only when `tensorflow-cpu` is
installed, pinned in the pip lock at that version and inside popV's declared range; any other
line fails. The build runs it after the pip install and fails on it; the smoke tests run it
again.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest).

## CUDA and GPUs

PyTorch (scVI, scANVI) and XGBoost are CUDA 12.9 builds whose runtime libraries are conda
packages inside the image; only the kernel driver comes from the host (`docker run --gpus`,
`apptainer exec --nv`). PyTorch carries kernels for `sm_50 sm_60 sm_70 sm_75 sm_80 sm_86 sm_90
sm_100 sm_120` and PTX for `compute_120`: the A100 (`sm_80`) and the RTX 5080 (`sm_120`); an
L40S (compute capability 8.9) runs the `sm_86` kernels. TensorFlow is the CPU-only build (no
`nvidia-*` wheel, `tf.test.is_built_with_cuda()` is false). Without a GPU everything runs on
the CPU.

## Calling popV offline

A staged model is a folder exactly as the popV organisation on Hugging Face serves it
(`metadata.json`, `preprocessing.json`, `minified_ref_adata.h5ad`, `scvi/`, `scanvi/`, the
classifier and index files). popV's ontology files are a second folder holding
`cl_popv.json`, `cl.ontology` and `cl.ontology.nlp.emb` under exactly these names. With both
given as paths popV opens no network connection and uses no Hugging Face client:

```python
from popv.hub import HubModel

model = HubModel(local_dir="<model folder>", ontology_dir="<ontology folder>")
annotated = model.annotate_data(query, query_batch_key="<batch column>",
                                save_path="<writable folder>", prediction_mode="fast")
```

- Never call `HubModel.pull_from_huggingface_hub()` (it downloads the model and the ontology)
  and never pass `gene_symbols=` (popV then maps genes through the CELLxGENE Census, online).
- The model folder may be read-only; popV writes `popv_output/predictions.csv` under
  `save_path`.
- **The query's `var_names` must be the model's feature IDs.** The hosted human models use
  unversioned Ensembl gene IDs (`ENSG...`); their reference `var` also lists the symbol
  (`feature_name`) and the versioned ID (`ensembl_id`) of each feature. What popV does when only
  part of the model's features are in the query: section "Measured".

### `fast` and `inference`

The image fixes neither; the caller chooses with `prediction_mode`.

- **`fast`** (the mode a pipeline step uses by default): the query alone is embedded and
  classified with the methods of popV's fast set that the model has (`KNN_SCVI`,
  `SCANVI_POPV` with one epoch of query training, `Support_Vector`, `XGboost`, `ONCLASS`,
  `CELLTYPIST`). The model's reference is still read into memory.
- **`inference`** (on request only): all eight methods, rebuilding neighbour graphs and UMAPs
  over query and reference together, so its cost grows with the reference, not the query.

Measured costs are in section "Measured".

## Environment contract

- `PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `python`, `bash`, `ps` and `micromamba` resolve without `conda activate`.
- `CONDA_PREFIX=/opt/conda`; `CONDA_DEFAULT_ENV` is not set.
- `PYTHONNOUSERSITE=1`: `~/.local/lib/python3.12/site-packages` is never on `sys.path`.
- `OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`: BLAS, OpenMP and PyTorch
  start single-threaded; a caller that has reserved more cores raises them.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
- `ENTRYPOINT` is empty; `CMD ["/bin/bash"]`.
- Default user `mambauser`; runs under any uid. Everything under `/opt` is owned by root,
  world-readable and not world-writable. Works on a read-only image, under Docker with
  `--read-only` and under Apptainer with `--cleanenv --no-home`.
- No package cache, no downloaded archive and no wheel in any layer (both lock files are
  bind-mounted into the build, not copied). The font cache is built at build time.
- The image sets no cache or configuration folder variable.

### What a caller exports

With a read-only home (`apptainer exec --no-home`, or a container user without a home), found
by running without each variable (check `caller_variables` repeats this on every smoke run):

| variable | without it |
|---|---|
| `NUMBA_CACHE_DIR` | `import popv` (through scanpy) fails: `cannot cache function ...: no locator available` |
| `CELLTYPIST_FOLDER` | `import popv` (through celltypist) fails: CellTypist creates its folder in the home at import |
| `KERAS_HOME` | Keras writes `/tmp/.keras` at import |
| `MPLCONFIGDIR` | Matplotlib warns and builds its font cache in a throw-away folder in every process |

Each points to a writable folder, for example below the task directory. `TMPDIR` should be a
writable task-local folder too: PyTorch keeps its compile cache there
(`torchinductor_<user>`).

```bash
export NUMBA_CACHE_DIR="$PWD/.numba"
export CELLTYPIST_FOLDER="$PWD/.celltypist"
export KERAS_HOME="$PWD/.keras"
export MPLCONFIGDIR="$PWD/.mpl"
```

No variable is needed for the model or the ontology (no `HF_HUB_OFFLINE`, no Hugging Face cache)
when both are passed as paths.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

`tests/checks.sh` (check `lock_matches_image`) runs this same line, and the build runs it after
the conda install and fails when the result differs from `environment.lock.txt`. Comparisons
drop lines starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-py-popv/tests/smoke.sh                        [IMAGE_REF]  # Docker, no GPU; CI runs this one only
MAGIC_SMOKE_GPU=1 bash containers/magic-py-popv/tests/smoke.sh      [IMAGE_REF]  # Docker with --gpus all
bash containers/magic-py-popv/tests/smoke_apptainer.sh              [IMAGE_REF]  # host Apptainer; --nv when nvidia-smi -L works
MAGIC_SMOKE_GPU=0 bash containers/magic-py-popv/tests/smoke_apptainer.sh [IMAGE_REF]  # host Apptainer, GPU hidden (no --nv)
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-py-popv:$(cat VERSION)`. Both scripts run
`tests/checks.sh` inside the image with no network (`--network none`; Apptainer `--net --network
none`), a read-only root file system, the caller's uid, a read-only home and a fresh scratch
directory, and print one `PASS`/`FAIL` line per check. Under Apptainer the container's `/tmp` is
a folder of that scratch directory.

| Check | What it proves |
|---|---|
| `path_without_activation` | `python`, `bash`, `ps`, `micromamba` resolve; `CONDA_PREFIX` is `/opt/conda`; Python 3.12 imports torch and tensorflow from an empty environment |
| `libraries_load` | every module in `LIBRARIES` imports and every entry point of every pip-installed distribution loads, with an audit hook on every socket and URL event: none occurs; popV 0.6.1, anndata 0.12.19, pynndescent 0.5.13, tensorflow-cpu 2.17.1; TensorFlow has no CUDA; torch is built for CUDA 12.9 with `sm_80`, `sm_86` and `sm_120` kernels (read without a device) |
| `read_only_non_root` | non-root, `/opt` not writable, root-owned (Docker) and world-readable |
| `lock_matches_image` | the installed conda packages equal `environment.lock.txt`; `pynndescent` is 0.5.13 |
| `pip_lock_matches_image` | the distributions pip installed are exactly the `name==version` lines of `requirements.pip.lock.txt` |
| `pip_check_filtered` | `pip check` reports nothing but the mapped `tensorflow` line (above) |
| `no_model_or_ontology` | no popV model file, no ontology file, no CellTypist model and no language model anywhere in the image; the only `.h5ad` is scanpy's own example dataset |
| `thread_caps` | the three thread variables are 1; torch uses one thread |
| `user_site_blocked` | a module planted under `$HOME/.local/lib/python3.12/site-packages` is not importable (and is, as a control, without `PYTHONNOUSERSITE`) |
| `caller_variables` | each variable of "What a caller exports" left out in turn has the effect listed there; with all four set, importing popV writes nothing to `/tmp` |
| `h5ad_crossing` | `tests/fixtures/anndata_0.14_crossing.h5ad`, written by anndata 0.14.0 (pandas 3.0), is read by this image's anndata 0.12.19 with every value equal (below) |
| `popv_fast_cpu` | `tests/popv_synthetic.py`: popV trains its fast set of methods on a synthetic reference (3 cell types, 2 batches, 360 cells, 200 genes, seed 42) with a miniature six-term ontology, then annotates a 90-cell query from that model folder in `fast` mode: all six methods run, at least 90 % of cells are labelled correctly, no network event |
| `gpu` | without a GPU: torch sees no device. With `MAGIC_SMOKE_GPU=1` (or `--nv`): `tests/gpu_check.py` (device, compute capability, a PyTorch CUDA matrix product) and the same popV run with scVI and scANVI on the GPU |

### The `.h5ad` crossing fixture

popV reads the `.h5ad` that the single-cell tier images write with anndata 0.14 and pandas 3.
The check uses a small committed file (70 KB) instead of a second image, so that it runs in
every smoke run, in CI and offline, without pulling a tier image of more than 10 GB.
`tests/fixtures/crossing_h5ad.py` holds the expected values and both modes: `write` made the
file in `ghcr.io/magic-analytics/magic-py-sc-core:1.0.0` (anndata 0.14.0, pandas 3.0.6) with
anndata's default settings, and `check` reads it here and compares every value. The object
covers nullable strings (a column with repeated values and missing entries, which anndata
writes as a categorical; a nullable string array with missing entries, in a DataFrame in
`uns`), pandas 3 default strings, nullable and plain Booleans, unordered and ordered
categoricals with missing entries, integers and floats, float32 CSR `X`, int32 CSR
`layers["raw_counts"]`, two `obsm` matrices and a nested `uns`. To rewrite it after a change of
the writer image (from `magic-containers/`):

```bash
docker run --rm --network none -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -v "$PWD/containers/magic-py-popv/tests/fixtures:/w" --entrypoint python \
  ghcr.io/magic-analytics/magic-py-sc-core:<version> -I /w/crossing_h5ad.py write /w/anndata_0.14_crossing.h5ad
```

## Measured

On an x86_64 workstation (32 cores, 123 GB, one RTX 5080):

- **Image:** 13.1 GB (`docker image inspect`: 13,131,002,598 bytes; conda layer 11.9 GB, PyPI
  layer 1.14 GB); Apptainer image converted from it 7.03 GB. Build 574 s
  (`docker build --network=host`, default `docker` build driver).
- **Smoke tests:** Docker about 70 s; Apptainer 2 to 4 minutes, including the conversion of
  the image.

**`fast` mode with the hosted pan-tissue human model** (`tabula_sapiens_All_Cells`: 16.4 GB,
1,136,208 reference cells, 4,000 features), network off, model and ontology folders read-only;
synthetic queries in two batches over the model's 4,000 Ensembl IDs. Wall time is the
`annotate_data` call; peak memory is the process's peak resident set (`ru_maxrss`) and the
container's peak with page cache (`memory.peak`). Six BLAS/OpenMP/PyTorch threads:

| query cells | device | wall time | peak resident memory | container peak | GPU memory (torch peak) |
|---|---|---|---|---|---|
| 20,000 | CPU | 156 s | 25.7 GB | 26.6 GB | – |
| 20,000 | GPU | 144 to 145 s | 26.8 to 26.9 GB | 27.6 to 28.2 GB | 1.02 GB |
| 100,000 | CPU | 608 s | 56.8 GB | 58.3 GB | – |
| 100,000 | GPU | 517 s | 58.3 GB | 60.2 GB | 1.02 GB |

The model's reference (`minified_ref_adata.h5ad`, 15.5 GB) is read into memory whole in `fast`
mode too, so memory is about 19 GB plus about 0.4 GB per 1,000 query cells (a straight line
through these two sizes; not measured beyond 100,000 cells). Most of the time goes to the kNN on
scVI (about 2.9 minutes at 100,000 cells on either device) and to scANVI's query training (4.1
minutes on the CPU, 2.2 on the GPU). In the GPU runs the container was seen using one CPU
thread while the classifiers ran (six in the CPU runs). The
hosted immune model (`tabula_sapiens_Immune`, 592,218 reference cells) annotates 300 cells in
31 s at 5.1 GB on one thread.

**`inference` mode** with the immune model, 300 query cells, eight threads, CPU: 42 minutes
and 24.5 GB, nearly all of it neighbour graphs and UMAPs over the 592,218 reference cells, so
the cost follows the reference size. It was not run with the pan-tissue model.

**Query genes that are not the model's features** (immune model, 300 cells, `fast`): the
missing features are filled with zeros by scVI's query padding, and popV runs every method and
returns a full result without an error.

| model features in the query | result |
|---|---|
| 100 % | runs; no warning |
| 90 % | runs; no warning |
| 60 % | runs; one `UserWarning`: "Query data contains less than 80% of reference var names. This may result in poor performance." |
| 40 % | runs; the same single warning |
| 0 % | `ValueError: No reference var names found in query data.` before any method runs |

So popV itself warns only below 80 % and stops only at 0 %: a caller that needs a floor
checks the overlap before calling.

## Rebuild procedure

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-py-popv:$(cat containers/magic-py-popv/VERSION)`.
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.

1. Change the pins in `environment.yml` (one exact version each, from conda-forge or bioconda)
   and, for a PyPI package, its line in `requirements.pip.lock.txt`.
2. Solve in a throwaway container with a scratch prefix mounted at `/opt/conda` (the prefix is
   not relocatable, so it is solved at its final path) and export the lock. The CUDA builds
   depend on the `__cuda` virtual package, and `CONDA_OVERRIDE_ARCHSPEC=x86_64` keeps the solve
   independent of the solving machine's CPU:
   ```bash
   docker run --rm --network host -u "$(id -u):$(id -g)" \
     -e HOME=/work/home -e CONDA_OVERRIDE_CUDA=12.9 -e CONDA_OVERRIDE_ARCHSPEC=x86_64 \
     -e MAMBA_ROOT_PREFIX=/work/root -e CONDA_PKGS_DIRS=/work/pkgs \
     -v "$S:/work" -v "$S/prefix:/opt/conda" \
     -v "$PWD/containers/magic-py-popv/environment.yml:/env/environment.yml:ro" \
     --entrypoint /bin/bash mambaorg/micromamba:2.10.0-debian13-slim -c \
     'micromamba create -y -p /opt/conda --strict-channel-priority -f /env/environment.yml >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-py-popv/environment.lock.txt
   ```
   `S` is an existing scratch directory under the workspace (never `/tmp`) holding an empty
   `prefix/` and a `home/`. A fresh solve also moves packages that `environment.yml` does not
   pin when upstream has published newer builds; compare the new lock with the old one and keep
   only the lines the change needs.
3. The PyPI lock: one `name==version --hash=sha256:<wheel hash>` line per wheel, the hashes
   taken from the PyPI JSON API (`https://pypi.org/pypi/<name>/<version>/json`, field
   `digests.sha256` of the `cp312` or `py3-none-any` manylinux x86_64 wheel). Install it into
   the solved prefix with `/opt/conda/bin/python -m pip install --no-deps --require-hashes
   --only-binary=:all: -r requirements.pip.lock.txt` and run `tests/pip_check_filtered.py`
   there before building.
4. Rebuild without cache (host network: the default bridge has no reliable DNS on the
   workstation; no GPU option is needed):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-py-popv/`
   The Dockerfile's build arguments `MAMBA_DOWNLOAD_THREADS` (2) and `MAMBA_REMOTE_MAX_RETRIES`
   (8) make micromamba fetch the 4.3 GB of packages over two connections with more retries;
   with more parallel transfers, large archives stalled and aborted the install on a slow link.
   They change how packages are fetched, never which.
5. Run the Docker smoke test with and without `MAGIC_SMOKE_GPU=1` and the Apptainer smoke test;
   all checks must pass.
