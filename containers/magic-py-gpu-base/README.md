# magic-py-gpu-base

Python 3.13 with CuPy and PyTorch on the CUDA 12.9 runtime, AnnData, a registered Jupyter
kernel and standalone Quarto 1.11.9: the MaGIC Python GPU tier for analysis notebooks rendered
with Quarto's Jupyter engine. Image: `ghcr.io/magic-analytics/magic-py-gpu-base:1.1.0`
(tag = `VERSION`). The image holds software only.

## Quarto route: the standalone release

Quarto is the standalone release
`https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-amd64.tar.gz`
(138,715,961 bytes, sha256 `9d037baa3b38ffac7217edca1d2e53760b0fab4d5749220740a32056e03a1530`,
checked by `ADD --checksum`), unpacked in a separate build stage into `/opt/quarto` (the
top-level directory `quarto-1.11.9/` is stripped). It carries its own deno, pandoc, dart-sass,
esbuild and typst and finds them from its own location, so **no `QUARTO_*` variable is set and
nothing depends on conda activation**. The conda `quarto` package is not installed. Quarto's
Jupyter engine runs `python3` from `PATH` (`/opt/conda/bin/python3`) and starts the kernel the
document names in its front matter.

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (242 packages in total, every one pinned by URL and md5; all from
conda-forge):

| conda package | version and build | Python module |
|---|---|---|
| `python` | 3.13.18 `hf47f18c_101_cp313` | Python 3.13.18 |
| `cupy` | 14.2.0 `py313hf580989_5` (with `cupy-core` 14.2.0 `py313h637229b_5`) | cupy |
| `pytorch` | 2.14.1 `cuda129_mkl_py313_h571fb29_300` (with `libtorch` 2.14.1 `cuda129_mkl_h546cc0b_300`) | torch |
| `numpy` | 2.4.6 `py313hf6604e3_0` | numpy |
| `pandas` | 3.0.6 `np2py313h4900a6c_0` | pandas |
| `scipy` | 1.17.1 `py313h4b8bb8b_1` | scipy |
| `anndata` | 0.14.0 `pyh742d864_0` | anndata |
| `h5py` | 3.16.0 `nompi_py313hce4e9db_105` | h5py |
| `matplotlib-base` | 3.11.2 `py313he85fb2c_2` | matplotlib |
| `pyyaml` | 6.0.5 `py313h2af15c8_0` | yaml |
| `ipykernel` | 7.4.0 `pyh4a3486f_0` | ipykernel |
| `nbclient` | 0.11.0 `pyhcf101f3_1` | nbclient |
| `nbformat` | 5.11.1 `pyhcf101f3_0` | nbformat |
| `jupyter_core` | 5.9.1 `pyhc90fa1f_0` | jupyter_core (the `jupyter` command) |
| `jupyter_client` | 8.10.0 `pyhcf101f3_0` | jupyter_client |
| `procps-ng` | 4.0.8 `h1e8adbd_0` | (`ps`, needed by Nextflow's task wrapper) |

`jupyter_core` and `jupyter_client` are dependencies of `ipykernel` in any case; they are
pinned directly because Quarto's Jupyter engine and `tests/checks.sh` use them directly
(`jupyter kernelspec list`, the kernel manager and client). No other package was added.

Notable packages that come with the solve: `cuda-version` 12.9, `cuda-cudart` 12.9.79,
`cuda-nvrtc` 12.9.86, `cuda-cudart-dev` 12.9.79 and `cuda-cccl` 12.9.27 (the headers CuPy's
run-time compiler needs), `libcublas` 12.9.2.10, `libcudnn` 9.10.2.21, `nccl` 2.32.7.1,
`triton` 3.7.1, `cuda-pathfinder` 1.10.0, `mkl` 2026.2.1 (numpy's BLAS: `libblas` is the MKL
variant), `ipython` 9.19.1, `fontconfig` 2.18.4.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest).

### Lock lines that differ from 1.0.0

1.1.0 exists so that an image built on this one can add RAPIDS 26.12 and `pyarrow` 26 without
moving a package of this lock. `cudf` 26.12 needs `numba` below 0.65, which needs `numpy`
below 2.5, and `pandas` 3.0; the `libarrow` 26 builds that fit this environment need the 1.0
lines of the AWS C libraries. Against the 1.0.0 lock, 1.1.0 changes exactly eight lines and adds or removes none:

| package | 1.0.0 | 1.1.0 |
|---|---|---|
| `numpy` | 2.5.5 `py313hb5f73ae_1` | 2.4.6 `py313hf6604e3_0` |
| `pandas` | 3.1.2 `np2py313h4900a6c_1` | 3.0.6 `np2py313h4900a6c_0` |
| `hdf5` | 2.2.0 `nompi_h918fce0_103` | 2.2.0 `nompi_hdbb200c_101` |
| `aws-c-auth` | 1.0.4 `h08ce118_2` | 1.0.0 `h7648d90_2` |
| `aws-c-http` | 1.2.0 `hb7dfbc4_0` | 1.0.0 `h392d1a3_1` |
| `aws-c-io` | 1.1.4 `h7c2bdf1_2` | 1.0.0 `h07ba609_0` |
| `aws-c-s3` | 1.5.3 `hc414f84_0` | 1.0.0 `hfe03eda_1` |
| `s2n` | 1.7.15 `hd0c8d78_1` | 1.7.7 `ha5dc4ae_0` |

The four AWS C libraries and `s2n` are dependencies of `hdf5` (its S3 file driver) and are not
used directly; the `hdf5` build is the one built against those lines (it requires
`aws-c-io >=1.0.0,<1.1.0a0` and the like). `environment.yml` names the six as held lines. Every
other line, among them Python, the CUDA runtime, `pytorch`, `cupy`, `scipy`, `anndata`, `h5py`
and MKL, is the 1.0.0 build.

## CUDA runtime and NVIDIA driver

The CUDA 12.9 runtime libraries are conda packages inside the image (`cuda-version` 12.9;
`cuda-cudart` and `cuda-nvrtc` are the 12.9 Update 1 releases). Only the kernel driver
(`libcuda`) comes from the host, through `docker run --gpus` or `apptainer exec --nv`.
PyTorch is built for `sm_50` to `sm_120` (`torch.cuda.get_arch_list()`); CuPy compiles its
kernels at run time for the device present.

Driver requirement, from the NVIDIA CUDA Toolkit release notes
(<https://docs.nvidia.com/cuda/cuda-toolkit-release-notes/index.html>):

- Table 4, "Corresponding Driver Versions (CUDA 12.9 and earlier)": CUDA 12.9 Update 1 needs
  Linux driver **>= 575.57.08** (12.9 GA: >= 575.51.03) for the full feature set.
- Table 3, "CUDA Toolkit and Minimum Required Driver Version for CUDA Minor Version
  Compatibility": a CUDA 12.x runtime runs on Linux driver **>= 525** through minor version
  compatibility (with the limits NVIDIA lists there, for example PTX compiled by a newer
  toolkit cannot be loaded by an older driver).

The conda packages state the same floor: `cuda-version` 12.9 constrains the `__cuda` virtual
package to `>=12`. Drivers of the CUDA 13 series (580 and later) run this image as well; it
was tested on driver 595.112.07 (CUDA 13.2).

## How the lock was solved

The CUDA builds of `pytorch` and `cupy` depend on the `__cuda` virtual package, which the
solver reads from the installed driver. The lock was solved once, in a throwaway
`mambaorg/micromamba:2.10.0-debian13-slim` container with `CONDA_OVERRIDE_CUDA=12.9`, by
creating the environment from `environment.yml` and exporting it with
`micromamba env export -p <prefix> --explicit --md5`. An explicit lock has no solver step, so
the Dockerfile installs it with no `CONDA_OVERRIDE_CUDA` and the build needs no GPU and no
driver (`docker build` is run without any GPU option).

The 1.1.0 lock was not solved again from `environment.yml`: it is the 1.0.0 lock with the eight
lines of "Lock lines that differ from 1.0.0" replaced in place. A new solve of
`environment.yml` would also move transitive packages to builds published since 1.0.0 (27 of
them on 2026-12-23, among them `libgcc`, `mkl` and `libcublas`). That the 242 lines are a
consistent environment was shown by a dry-run solve with every package pinned at its locked
name, version and build, which returned exactly the 242 URLs and md5 values of the lock (see
"Rebuild procedure", step 4). `CONDA_OVERRIDE_ARCHSPEC=x86_64` was set for it, so the
CPU of the solving machine cannot enter a lock.

## Environment contract

- `PATH=/opt/quarto/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `python`, `jupyter`, `quarto`, `bash`, `ps` and `micromamba` resolve without
  `conda activate` and without the entrypoint.
- `CONDA_PREFIX=/opt/conda`: CuPy finds the CUDA headers for its run-time compiler (NVRTC)
  through `cuda-pathfinder`, whose conda search step reads `CONDA_PREFIX`. With the variable
  empty, every CuPy kernel compilation fails with `RuntimeError: Failed to find CUDA headers`
  (shown under `apptainer exec --cleanenv --nv --env CONDA_PREFIX=`). The image sets it because
  nothing activates the environment, and Apptainer's `--cleanenv` keeps only the image's `ENV`.
  `CONDA_DEFAULT_ENV` is not set.
- `PYTHONNOUSERSITE=1`: `~/.local/lib/python3.13/site-packages` is never on `sys.path`, so a
  bind-mounted home directory cannot shadow or extend the pinned environment.
- `OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`: numpy's BLAS (MKL)
  and PyTorch's intra-op pool start with one thread; a caller that has reserved more cores
  raises them explicitly.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`. No `QUARTO_*` variable.
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- Default user `mambauser` (uid 57439); runs under any uid. Everything under `/opt` is owned by
  root, world-readable and not world-writable. Works on a read-only image, under Docker with
  `--read-only` and under Apptainer with `--cleanenv --no-home`.
- No package cache, no downloaded archive in any layer (`micromamba clean -afy` in the install
  layer; the lock file is bind-mounted into the build, not copied).
- `MAMBA_ROOT_PREFIX=/opt/conda` and the other `MAMBA_*` variables come from the base image.

### Caches and HOME

- The fontconfig cache is built into the image (`fc-cache` at build time).
- Matplotlib keeps its font list under `MPLCONFIGDIR` or `$XDG_CACHE_HOME/matplotlib`, and can
  only use a writable directory there. With a writable `XDG_CACHE_HOME` or `HOME` (the Quarto
  render environment) it builds the list there once; with neither, it falls back to a temporary
  directory under `TMPDIR` with a warning and still draws.
- **CuPy needs a writable kernel cache directory at import time**: `import cupy` creates
  `~/.cupy/kernel_cache` (or `$CUPY_CACHE_DIR`) and fails with `OSError` when it cannot.
  `anndata` imports `cupy` when it is installed, so `import anndata` fails the same way. Every
  caller therefore provides a writable `HOME` (an interactive home directory, or the task
  directory as the Quarto render environment does) or sets `CUPY_CACHE_DIR` to a writable
  directory. Under `apptainer exec --no-home` the home directory inside the container is
  read-only, and `--env HOME=` is refused by Apptainer; set `HOME` inside the task script or
  pass `--env CUPY_CACHE_DIR=<writable dir>`.

### Conda activation scripts

`/opt/conda/etc/conda/activate.d/` holds `libblas_mkl_activate.sh`, `libtorch_activate.sh`,
`libglib_activate.sh` and `libxml2-split_activate.sh`. None is baked into the image `ENV`:
the checks below pass without activation, including the thread caps and the GPU path.

## Jupyter kernel

The kernelspec `magic-py-gpu-base` is registered in the environment itself, at
`/opt/conda/share/jupyter/kernels/magic-py-gpu-base/kernel.json` (written by
`python -m ipykernel install --prefix /opt/conda`), display name
`MaGIC Python GPU (magic-py-gpu-base)`, `argv[0]` `/opt/conda/bin/python`. Jupyter finds it
through `sys.prefix`, with no user directory. A document renders on it when its front matter
names it with a full kernelspec block:

```yaml
jupyter:
  kernelspec:
    display_name: "MaGIC Python GPU"
    language: python
    name: magic-py-gpu-base
```

The stock `python3` kernelspec from `ipykernel` is also present. At start-up ipykernel 7.4
logs `Kernel is running over TCP without encryption`; the kernel listens on the loopback
interface only.

## PyPI-only packages

No PyPI package is installed in this image. A later tier that needs a package that exists only
on PyPI follows this rule:

- a second lock file next to `environment.lock.txt`, listing every PyPI distribution with an
  exact version and its `--hash=sha256:` values;
- installed in a separate layer after the conda layer with
  `pip install --no-deps --require-hashes -r <lock>`;
- `pip check` added to `tests/checks.sh`;
- never an unpinned or unhashed `pip install`.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

It runs under `/bin/sh`, offline, as a non-root uid, prints the lock to standard output and
contains no single quote. `tests/checks.sh` (check `lock_matches_image`) runs this same line.
Comparisons drop lines starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-py-gpu-base/tests/smoke.sh                       [IMAGE_REF]  # Docker, no GPU; CI runs this one only
MAGIC_SMOKE_GPU=1 bash containers/magic-py-gpu-base/tests/smoke.sh     [IMAGE_REF]  # Docker with --gpus all
bash containers/magic-py-gpu-base/tests/smoke_apptainer.sh             [IMAGE_REF]  # host Apptainer; --nv when nvidia-smi -L works
MAGIC_SMOKE_GPU=0 bash containers/magic-py-gpu-base/tests/smoke_apptainer.sh [IMAGE_REF]  # host Apptainer, GPU hidden (no --nv)
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-py-gpu-base:$(cat VERSION)`. Both
scripts run `tests/checks.sh` inside the image with no network (`--network none`; Apptainer
`--net --network none`, loopback only), a read-only root file system, the caller's uid and a
fresh scratch directory, and print one `PASS`/`FAIL` line per check:

| Check | What it proves |
|---|---|
| `path_without_activation` | `python`, `quarto`, `bash`, `ps`, `micromamba`, `jupyter` resolve; `CONDA_PREFIX` is `/opt/conda`; Python 3.13 runs from an empty environment by absolute path |
| `libraries_load` | every module in `LIBRARIES` imports; prints the Python, cupy, torch, anndata and numpy versions; torch and CuPy use the CUDA 12.9 runtime |
| `read_only_non_root` | non-root, `/opt` not writable, root-owned and world-readable; with an unwritable `HOME` every library loads (with `CUPY_CACHE_DIR` set) and Matplotlib draws; notes what `import cupy` does without it |
| `lock_matches_image` | the installed package set equals `environment.lock.txt` |
| `quarto_version` | `quarto --version` is 1.11.9, also from an empty environment |
| `thread_caps` | the three thread variables are 1; numpy's BLAS (MKL) and torch report one thread |
| `user_site_blocked` | a module planted under `$HOME/.local/lib/python3.13/site-packages` is not importable (and is, as a control, without `PYTHONNOUSERSITE`) |
| `kernelspec_registered` | `jupyter kernelspec list --json` shows `magic-py-gpu-base` in `/opt/conda` with the expected display name and interpreter |
| `kernel_executes` | the kernel starts under `jupyter_client` and returns `2` for `1 + 1` |
| `anndata_roundtrip` | an AnnData with layers, `obsm` and `uns` survives a write to `.h5ad` and a read |
| `quarto_render_python` | `tests/smoke.qmd` renders on the kernel under the Quarto guardrail environment (`HOME`, hidden `.tmp`, the three XDG directories in the working directory) to one self-contained HTML with the Matplotlib figure embedded, no cache warning, no kernel left running |
| `gpu` | `tests/gpu_check.py`: with a visible device, a CuPy `ElementwiseKernel` (float16 and float32) compiled by NVRTC and a PyTorch CUDA matrix product, with the device name; with none, a note (and a failure when the smoke script gave the container a GPU) |

`checks.sh` gives the checks a fresh writable `HOME` under the scratch directory (see
"Caches and HOME"). The module list to extend when a package is added is `LIBRARIES` in
`tests/checks.sh`.

## Measured

Build of 1.0.0 on an x86_64 workstation (`docker build --no-cache --network=host`, default
`docker` build driver):

- Download: 242 packages, 4,091,772,010 bytes compressed (sum of the package files in the lock).
- Image: 11.2 GB (`docker image ls`; 11,217,891,743 bytes); the conda environment is
  10.7 GB of it. The largest pushed layer is 6.30 GB compressed.
- Build time: 58 s with a fast network (install step 48 s).
- Disk during the build: peak about 15.6 GB above the starting point (package archives and
  their extracted copies in the install step), about 11.9 GB afterwards (the build cache and
  the image share their layers with this driver).
- With a `docker-container` Buildx builder and `--load` (what `docker/setup-buildx-action`
  creates by default): 246 s, builder cache 18.6 GB (layer snapshots plus the 6.3 GB
  compressed export) and the loaded image 11.2 GB side by side, about 30 to 32 GB in total at
  the end of the build.

Build of 1.1.0 on the same workstation (`docker build --no-cache --network=host`, default
`docker` build driver): download 242 packages, 4,089,450,923 bytes compressed; image 11.2 GB
(11,206,370,141 bytes); build time 71 s (install step 56 s).

## Rebuild procedure (adding a package)

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-py-gpu-base:$(cat containers/magic-py-gpu-base/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`).
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.
Every step that runs the solver sets `CONDA_OVERRIDE_CUDA=12.9`, so it works on a machine
without a GPU and always targets the CUDA 12.9 builds.

1. Choose each package to add, with one exact version from conda-forge.
2. Add each spec, pinned (`conda-forge::package=version`), to `environment.yml`.
3. Dry-run solve and keep the output (record only; the lock below decides what is installed):
   ```bash
   docker run --rm --network host -e CONDA_OVERRIDE_CUDA=12.9 \
     -v "$PWD/containers/magic-py-gpu-base/environment.yml:/tmp/environment.yml:ro" \
     mambaorg/micromamba:2.10.0-debian13-slim micromamba create --dry-run -n solve -f /tmp/environment.yml
   ```
4. Regenerate the lock **without re-solving the existing pins**: in a throwaway container of
   the current image, as root, install the new specs with `--freeze-installed`, then print the
   lock with the lock export command:
   ```bash
   docker run --rm --network host -u 0 -e CONDA_OVERRIDE_CUDA=12.9 --entrypoint /bin/sh "$IMG" -c \
     'micromamba install -n base -y --freeze-installed -c conda-forge "conda-forge::<package>=<version>" >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-py-gpu-base/environment.lock.txt.new
   grep -v '^[#@]' containers/magic-py-gpu-base/environment.lock.txt     | sort > "$S/old.sorted"
   grep -v '^[#@]' containers/magic-py-gpu-base/environment.lock.txt.new | sort > "$S/new.sorted"
   comm -23 "$S/old.sorted" "$S/new.sorted" | wc -l   # must be 0: no existing line changed or vanished
   comm -13 "$S/old.sorted" "$S/new.sorted"           # the added packages only
   mv containers/magic-py-gpu-base/environment.lock.txt.new containers/magic-py-gpu-base/environment.lock.txt
   ```
   If the install fails, or the first `comm` count is not 0, a new package needs an existing
   pin to move: stop. This procedure only adds packages; it never moves an existing pin. A
   package that is already in the lock as a dependency keeps its locked version (pin that
   version in `environment.yml`). (Tried on 1.0.0 with `conda-forge::tabulate=0.9.0`: 0 lines
   changed, one line added.)

   The 1.1.0 lock is the one exception (see "Lock lines that differ from 1.0.0"): eight lines
   were replaced in the lock by hand, and the result was checked with a solve that pins every
   line. `$S/pinned.yml` holds one spec per lock line, `conda-forge::<name>==<version>=<build>`:
   ```bash
   docker run --rm --network host -e CONDA_OVERRIDE_CUDA=12.9 -e CONDA_OVERRIDE_ARCHSPEC=x86_64 \
     -v "$S/pinned.yml:/tmp/environment.yml:ro" mambaorg/micromamba:2.10.0-debian13-slim \
     micromamba create --dry-run --json -n solve -f /tmp/environment.yml > "$S/solve.json"
   ```
   The solve must succeed, and the `url` and `md5` of every `LINK` action in `solve.json` must
   equal a lock line, with none left over on either side.
5. Add the new modules to `LIBRARIES` in `tests/checks.sh`.
6. Rebuild without cache (host network: the default bridge has no DNS on the workstation; no
   GPU option is needed):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-py-gpu-base/`
7. Run the Docker smoke test with and without `MAGIC_SMOKE_GPU=1` and the Apptainer smoke test
   with and without the GPU; all checks must pass.

## Changes

- `1.0.0` (2026-12-16): first release.
- `1.1.0` (2026-12-23): `numpy` 2.4.6 and `pandas` 3.0.6 in place of 2.5.5 and 3.1.2, and the
  `hdf5` build with the AWS C libraries and `s2n` it is built against at their 1.0 lines, so
  that RAPIDS 26.12 and `pyarrow` 26 install on this image without moving a package (see "Lock
  lines that differ from 1.0.0"). Nothing else changed: the same 242 package names, the same
  environment contract, kernelspec, Quarto and checks.
