# magic-py-cellbender

CellBender 0.4.0 (`cellbender remove-background`, ambient RNA removal) with PyTorch 2.14.1 built
for CUDA 12.9, on Python 3.13. A tool image for pipeline steps: no Jupyter kernel of its own, no
Quarto. Image: `ghcr.io/magic-analytics/magic-py-cellbender:1.0.0` (tag = `VERSION`). The image
holds software only.

## Packages

Direct dependencies (`environment.yml`), with the exact builds installed from
`environment.lock.txt` (241 packages, every one pinned by URL and md5; conda-forge and
bioconda). No PyPI package is installed.

| conda package | version and build | channel |
|---|---|---|
| `python` | 3.13.18 `hf47f18c_101_cp313` | conda-forge |
| `pytorch` | 2.14.1 `cuda129_mkl_py313_h571fb29_300` (with `libtorch` 2.14.1 `cuda129_mkl_h546cc0b_300`) | conda-forge |
| `cellbender` | 0.4.0 `pyhdfd78af_1` | bioconda |
| `procps-ng` | 4.0.8 `h1e8adbd_0` (`ps`, needed by Nextflow's task wrapper) | conda-forge |

Notable packages that come with the solve: `pyro-ppl` 1.9.2, `anndata` 0.14.0, `numpy` 2.5.5,
`pandas` 3.1.2, `scipy` 1.18.1, `pytables` 3.11.1, `nbconvert` 7.18.0 and `ipykernel` 7.4.0
(CellBender's HTML report), `cuda-version` 12.9, `libcudnn` 9.10.2.21, `nccl` 2.32.7.1,
`triton` 3.7.1. The PyTorch build is the one `magic-py-gpu-base` 1.0.0 uses.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest).

## CUDA and GPUs

The CUDA 12.9 runtime libraries are conda packages inside the image; only the kernel driver
(`libcuda`) comes from the host (`docker run --gpus`, `apptainer exec --nv`). CUDA 12.9 needs
Linux driver 575.57.08 or newer for the full feature set and runs on 525 or newer through minor
version compatibility (NVIDIA CUDA Toolkit release notes, tables 3 and 4).

PyTorch carries kernels for `sm_50 sm_60 sm_70 sm_75 sm_80 sm_86 sm_90 sm_100 sm_120` and PTX
for `compute_120`. That covers the A100 (`sm_80`) and the RTX 5080 (`sm_120`). An L40S (compute
capability 8.9) has no `sm_89` kernels of its own and runs the `sm_86` ones (CUDA binary
compatibility within major version 8).

`cellbender remove-background --cuda` runs on the GPU. Without `--cuda` it runs on the CPU, with
`--cpu-threads` threads.

## Environment contract

- `PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `python`, `cellbender`, `bash`, `ps` and `micromamba` resolve without `conda activate`.
- `CONDA_PREFIX=/opt/conda`; `CONDA_DEFAULT_ENV` is not set.
- `PYTHONNOUSERSITE=1`: `~/.local/lib/python3.13/site-packages` is never on `sys.path`.
- `OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`: BLAS, OpenMP and PyTorch
  start single-threaded; a caller that has reserved more cores raises them and passes
  `--cpu-threads`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
- `ENTRYPOINT` is empty; `CMD ["/bin/bash"]`.
- Default user `mambauser`; runs under any uid. Everything under `/opt` is owned by root,
  world-readable and not world-writable. Works on a read-only image, under Docker with
  `--read-only` and under Apptainer with `--cleanenv --no-home`.
- No package cache and no downloaded archive in any layer (the lock file is bind-mounted into
  the build, not copied).
- The image sets no cache or configuration folder variable.

### What a caller exports

CellBender writes its results to the working directory, including `ckpt.tar.gz` (its
checkpoint) next to the outputs. It then writes an HTML report by executing a notebook through
`nbconvert`, which starts Jupyter and IPython; Jupyter creates its configuration folder at
start-up. With a read-only home (`apptainer exec --no-home`, or a container user without a home)
the removal still succeeds but **no report is written**. Unless `HOME` is a writable folder, a
caller exports these five variables, pointing at writable folders (for example below the task
directory):

```bash
export MPLCONFIGDIR="$PWD/.mpl"
export JUPYTER_CONFIG_DIR="$PWD/.jupyter"
export JUPYTER_DATA_DIR="$PWD/.jupyter/data"
export JUPYTER_RUNTIME_DIR="$PWD/.jupyter/runtime"
export IPYTHONDIR="$PWD/.ipython"
```

The smoke tests run CellBender with exactly these set and `HOME` read-only.

### The HTML report is not a published page

`<output>_report.html` loads RequireJS and MathJax from `cdnjs.cloudflare.com` and links to
GitHub, so it is not self-contained and does not display offline. Treat it as a diagnostic file
of the step, not as a page of a report.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

`tests/checks.sh` (check `lock_matches_image`) runs this same line. Comparisons drop lines
starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-py-cellbender/tests/smoke.sh                        [IMAGE_REF]  # Docker, no GPU; CI runs this one only
MAGIC_SMOKE_GPU=1 bash containers/magic-py-cellbender/tests/smoke.sh      [IMAGE_REF]  # Docker with --gpus all
bash containers/magic-py-cellbender/tests/smoke_apptainer.sh              [IMAGE_REF]  # host Apptainer; --nv when nvidia-smi -L works
MAGIC_SMOKE_GPU=0 bash containers/magic-py-cellbender/tests/smoke_apptainer.sh [IMAGE_REF]  # host Apptainer, GPU hidden (no --nv)
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-py-cellbender:$(cat VERSION)`. Both
scripts run `tests/checks.sh` inside the image with no network (`--network none`; Apptainer
`--net --network none`), a read-only root file system, the caller's uid, a read-only home and a
fresh scratch directory, and print one `PASS`/`FAIL` line per check:

| Check | What it proves |
|---|---|
| `path_without_activation` | `python`, `cellbender`, `bash`, `ps`, `micromamba` resolve; `CONDA_PREFIX` is `/opt/conda`; Python 3.13 imports torch and cellbender from an empty environment; `cellbender --version` is 0.4.0 |
| `libraries_load` | every module in `LIBRARIES` imports; prints the versions; torch is built for CUDA 12.9 and carries `sm_80`, `sm_86` and `sm_120` kernels (read without a device) |
| `read_only_non_root` | non-root, `/opt` not writable, root-owned (Docker) and world-readable |
| `lock_matches_image` | the installed package set equals `environment.lock.txt` |
| `pip_check` | `pip check` finds no broken requirement; no distribution was installed by pip |
| `thread_caps` | the three thread variables are 1; torch uses one thread |
| `user_site_blocked` | a module planted under `$HOME/.local/lib/python3.13/site-packages` is not importable (and is, as a control, without `PYTHONNOUSERSITE`) |
| `cellbender_cpu` | `cellbender remove-background` on a synthetic raw matrix (`tests/synthetic_raw_matrix.py`: 200 cells, 2,800 empty droplets, seed 42), 5 epochs on the CPU, with the five variables above set: it calls at least 190 of the 200 simulated cells and at most 20 others, and writes the report |
| `gpu` | without a GPU: torch sees no device. With `MAGIC_SMOKE_GPU=1` (or `--nv`): `tests/gpu_check.py` (device, compute capability, a PyTorch CUDA matrix product) and the same CellBender run with `--cuda` |

## Measured

Build of 1.0.0 on an x86_64 workstation (`docker build --network=host`, default `docker`
build driver): 197 s; image 10.7 GB (`docker image inspect`: 10,696,544,179 bytes); Apptainer
image converted from it 6.23 GB. The synthetic CellBender run takes 11 to 13 s on one CPU
thread and 11 s on an RTX 5080.

## Rebuild procedure

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-py-cellbender:$(cat containers/magic-py-cellbender/VERSION)`.
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.

1. Change the pins in `environment.yml` (one exact version each, from conda-forge or bioconda).
2. Solve in a throwaway container with a scratch prefix mounted at `/opt/conda` (the prefix is
   not relocatable, so it is solved at its final path) and export the lock. The CUDA build of
   pytorch depends on the `__cuda` virtual package, and `CONDA_OVERRIDE_ARCHSPEC=x86_64` keeps
   the solve independent of the solving machine's CPU:
   ```bash
   docker run --rm --network host -u "$(id -u):$(id -g)" \
     -e HOME=/work/home -e CONDA_OVERRIDE_CUDA=12.9 -e CONDA_OVERRIDE_ARCHSPEC=x86_64 \
     -e MAMBA_ROOT_PREFIX=/work/root -e CONDA_PKGS_DIRS=/work/pkgs \
     -v "$S:/work" -v "$S/prefix:/opt/conda" \
     -v "$PWD/containers/magic-py-cellbender/environment.yml:/env/environment.yml:ro" \
     --entrypoint /bin/bash mambaorg/micromamba:2.10.0-debian13-slim -c \
     'micromamba create -y -p /opt/conda --strict-channel-priority -f /env/environment.yml >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-py-cellbender/environment.lock.txt
   ```
   `S` is an existing scratch directory under the workspace (never `/tmp`) holding an empty
   `prefix/` and a `home/`.
3. Rebuild without cache (host network; no GPU option is needed):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-py-cellbender/`
4. Run the Docker smoke test with and without `MAGIC_SMOKE_GPU=1` and the Apptainer smoke test;
   all checks must pass.
