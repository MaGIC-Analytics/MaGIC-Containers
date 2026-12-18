# MaGIC-Containers

Container images of the Molecular and Genomics Informatics Core (MaGIC). Each folder under
`containers/` defines one image; GitHub Actions builds it, smoke-tests it and publishes it as
`ghcr.io/magic-analytics/<image>:<VERSION>`. The images hold software and bundled reference data
only; analysis code lives in the module and pipeline repositories. The analysis images run
under Docker and under Apptainer: read-only, under any uid, with every tool on `PATH` without
`conda activate`.

## Images

| Image | `VERSION` | What it holds | Used by | Size | Quarto | Jupyter kernel | GPU stack |
|---|---|---|---|---|---|---|---|
| [`magic-devtools`](containers/magic-devtools/Dockerfile) | `4.2.2-1` | Nextflow 26.10.5, nf-test 0.9.5, nf-core/tools 4.2.2 and the Docker CLI 29.10.1, on `nfcore/tools:4.2.2` | the `nfx` wrapper ([`containers/magic-devtools/nfx`](containers/magic-devtools/nfx)) that runs Nextflow, nf-test and nf-core on a workstation | 1.34 GB | no | no | no |
| [`magic-py-gpu-base`](containers/magic-py-gpu-base/README.md) | `1.0.0` | Python 3.13 with CuPy 14.2 and PyTorch 2.14 on the CUDA 12.9 runtime, AnnData 0.14, pandas, SciPy, Matplotlib, ipykernel | Python GPU tier: notebook kernel `magic-py-gpu-base`; the GPU step and its stage render in the verification workflow of MaGIC-Workbench | 11.2 GB | 1.11.9 | yes: kernelspec `magic-py-gpu-base` registered in the image | yes: CUDA 12.9 runtime, NVIDIA driver 575.57.08 or newer on the host |
| [`magic-r-sc-base`](containers/magic-r-sc-base/README.md) | `1.0.0` | R 4.5.3 with anndataR 1.2.3 and rhdf5 (native `.h5ad`), IRkernel 1.3.2, knitr, rmarkdown, ggplot2, yaml, jsonlite; no Python | R single-cell tier: notebook kernel `magic-r-sc-base`; the R step and its stage render in the verification workflow; default container of `QUARTO_STAGE` | 2.24 GB | 1.11.9 | yes: IRkernel (the kernelspec is deployed on the host) | no |
| [`magic-quarto-assemble`](containers/magic-quarto-assemble/README.md) | `1.0.0` | Quarto, `jq`, `procps-ng`; deliberately no R, no Python, no Jupyter | `QUARTO_ASSEMBLE` (report assembly from frozen stage results); `magic-render --assemble` | 548 MB | 1.11.9 | no | no |
| [`magic-r-de`](containers/magic-r-de/README.md) | `1.0.2` | R 4.5.3 / Bioconductor 3.22: tximport, DESeq2, apeglm, ashr, limma, ComplexHeatmap and plotting packages; IRkernel 1.3.2, knitr, rmarkdown, plotly, DT; no Python | `TXIMPORT`, `DESEQ2`, `DE_PLOTS` (magic-rnaseq) and their stage notebooks; notebook kernel `magic-r-de` | 2.52 GB | 1.11.9 | yes: IRkernel (the kernelspec is deployed on the host) | no |
| [`magic-r-enrich`](containers/magic-r-enrich/README.md) | `1.0.2` | R 4.5.3 / Bioconductor 3.22: fgsea, clusterProfiler, enrichplot, GSVA, WGCNA, igraph, ggraph; bundled MSigDB 2026.1 and STRING v12.0 tables; IRkernel 1.3.2, knitr, rmarkdown, plotly, DT | `PATHWAY`, `GSVA`, `WGCNA`, `STRING_PPI` (magic-rnaseq) and their stage notebooks; notebook kernel `magic-r-enrich` | 3.40 GB | 1.11.9 | yes: IRkernel (the kernelspec is deployed on the host) | no |
| [`magic-r-report`](containers/magic-r-report/README.md) | `1.0.0` | Quarto with R 4.5.3, knitr, rmarkdown, DT, plotly | `QUARTO_REPORT` (the magic-rnaseq report) | 2.24 GB | 1.11.9 | no | no |

Sizes are the uncompressed image as `docker image ls` reports it. Quarto is always the
standalone release in `/opt/quarto`, pinned by sha256, never the conda package. Each image
README lists the exact packages, the environment contract, the checks and the rebuild
procedure.

## How an image is built and released

An image folder:

```
containers/<image>/
  Dockerfile                 micromamba base image pinned by digest; Quarto, where present, in its own build stage
  environment.yml            the direct dependencies, each pinned as channel::package=version
  environment.lock.txt       the explicit lock: every package by URL and md5
  VERSION                    the image tag (no leading v)
  README.md                  packages, environment contract, checks, measured size, rebuild procedure
  tests/checks.sh            the checks, run inside the image
  tests/smoke.sh             runs checks.sh under Docker
  tests/smoke_apptainer.sh   runs checks.sh under host Apptainer
```

`magic-devtools` is the exception: it is built on the nf-core tools image, has no environment
files and is tested by `tests/smoke.sh` and `tests/acceptance.sh`.

- **The explicit lock is the only input of the install.** The Dockerfile bind-mounts
  `environment.lock.txt` and installs it with no solver step, removes every package cache in
  the same layer, and leaves `/opt` owned by root and world-readable. `environment.yml` records
  what was asked for; the lock decides what is installed. The check `lock_matches_image`
  compares the installed packages with the lock.
- **Two smoke scripts.** `tests/smoke.sh [IMAGE_REF]` runs `tests/checks.sh` under Docker with no
  network, a read-only root file system and the caller's uid; it is the only test CI runs.
  `tests/smoke_apptainer.sh [IMAGE_REF]` runs the same checks with host Apptainer
  (`apptainer exec --cleanenv --no-home`) and is run locally before a release. Both print one
  `PASS` or `FAIL` line per check.
- **What CI does** ([`.github/workflows/build.yml`](.github/workflows/build.yml)): on a pull
  request, a push to `main` or a manual run, it selects every image folder that changed (a
  change to `.md` files alone does not count), refuses to continue when
  `ghcr.io/<owner>/<image>:<VERSION>` is already published, builds and loads the image, runs
  `tests/smoke.sh` on it and, on pushes to `main` and manual runs only, pushes the image it
  tested and writes the digest to the job summary. Pull requests never push.
- **A published tag is never rebuilt.** Any change to an image after its tag is on GHCR starts
  with a new `VERSION` (and the matching `org.opencontainers.image.version` label in the
  Dockerfile); CI fails otherwise.
- **A new image must be public.** After the first push of a new image, check once that its
  GHCR package can be pulled without a login, and make it public in the package settings if it
  cannot: pipelines, CI runs and clusters pull anonymously.

Adding a package to an existing image follows the "Rebuild procedure" of its README: pin the
spec in `environment.yml`, extend the lock in a throwaway container of the current image
without moving any existing pin, add the library to `LIBRARIES` in `tests/checks.sh`, rebuild,
run both smoke scripts.

## Tier images and parity

A *tier image* is an image that serves two roles from one file: a pipeline task runs in it, and
the Jupyter kernel of the same name runs in it when an analyst reopens that task's stage
notebook. `magic-py-gpu-base`, `magic-r-sc-base`, `magic-r-de` and `magic-r-enrich` (from
1.0.2) are tier images; `magic-quarto-assemble` builds the report from the frozen notebook
results and runs no code. A tier image therefore carries, besides its analysis packages, a
kernel (ipykernel or IRkernel), the notebook engine (Jupyter or knitr), and Quarto in
`/opt/quarto`, and its smoke tests prove that a kernel starts and that a stage notebook renders
into a freeze entry.

A pipeline release pins its tier images, with their versions, in `assets/magic_kernels.json`.
The tools in [MaGIC-Workbench](https://github.com/MaGIC-Analytics/MaGIC-Workbench) deploy those
exact images as kernels on a cluster's shared storage (the same image file that Nextflow uses),
start JupyterLab sessions with only those kernels, and re-render a notebook in its tier image.
Its parity checker keeps the versions in the kernels file equal to the pipeline's `container`
settings. How a pipeline adopts this: `docs/pipeline_adoption.md` in MaGIC-Workbench.

## Packages that exist only on PyPI

No image installs a package from PyPI today. When one is needed, the rules are:

- **conda-forge or bioconda first.** PyPI only when no conda package exists, and the image
  README records the package and that reason.
- **A second lock file** beside `environment.lock.txt`: `requirements.lock.txt`, with every
  package pinned with `==` and followed by `--hash=sha256:` lines for the wheels used, every
  transitive dependency listed. It is generated in a throwaway container, with a command that
  the image README records.
- **Installed in its own `RUN` layer, directly after the conda layer,** by the environment's own
  `pip` (`/opt/conda/bin/pip`) with `--require-hashes --no-deps --only-binary :all:
  --no-cache-dir -r requirements.lock.txt`: wheels only, no source build, no dependency that
  the lock does not list, no cache left in the layer.
- **The smoke test** runs `pip check` and imports the package with no network.
- **`PYTHONNOUSERSITE=1` stays set** in the image, so nothing from a user's site-packages can
  shadow the package.

The four `pip install` options and `pip check` exist in the pip of `magic-py-gpu-base:1.0.0`
(pip 26.3.1, part of its conda lock); with any `--hash` line in a requirements file, pip
requires hashes for every requirement. The R images have no pip and need none.

## The RNA-seq images as tier images (1.0.2)

`magic-r-de` and `magic-r-enrich` 1.0.2 are tier images, built on the pattern of
`magic-r-sc-base`: magic-rnaseq can render the stage notebook of each differential-analysis
step in the image of that step, and an analyst can reopen it on a kernel of that image. Each
holds, besides its 1.0.1 analysis packages:

- IRkernel 1.3.2, knitr 1.52, rmarkdown 2.32 and yaml 2.3.12 (the kernel and the notebook engine);
- the htmlwidgets of an interactive page: plotly 4.12.1, DT 0.34.0, htmltools 0.5.9;
- the standalone Quarto 1.11.9 in `/opt/quarto` (the build stage of `magic-r-sc-base`, same
  tarball and sha256), first on `PATH` (in `magic-r-enrich` before `/opt/magic/bin`).

No kernelspec is registered in either image: as for `magic-r-sc-base`, `magic-deploy-kernels`
writes it on the host from the pipeline's `magic_kernels.json`. `R_LIBS_USER` and the rest of
the environment contract are those of 1.0.1. `magic-r-enrich` also holds Python 3.15.2, a
dependency of `bioconductor-data-packages`; a knitr notebook never uses it, so the `no_python`
check applies to `magic-r-de` only.

**The results of 1.0.1 are kept.** The explicit lock of each image extends the 1.0.1 lock:

| Image | Lock lines of 1.0.1 changed | Packages added | Packages |
|---|---|---|---|
| `magic-r-enrich` | none | 11 | 416 |
| `magic-r-de` | six system libraries: `openssl` 4.1.1 to 3.6.5, `libcurl` and `curl` 8.23.0 to 8.24.0, new builds of `krb5`, `libnghttp2` and `libssh2` | 42 | 249 |

Every conda-forge build of `r-plotly` needs `r-httr` and `r-openssl`, and `r-openssl` needs
`openssl` below 4; that is the only reason any 1.0.1 line of `magic-r-de` moved. In both images
every R and Bioconductor package and every numerical library (OpenBLAS, LAPACK, `libgfortran`,
`libgomp`) is the 1.0.1 build, byte for byte in the lock. The nf-test suites of the seven
analysis modules pass on the 1.0.2 tags with every snapshot unchanged.

Besides the checks of 1.0.1, each image's smoke test proves `quarto_version`,
`irkernel_starts`, `quarto_render_r`, `freeze_written` and `widgets_freeze` (a knitr stage
notebook with one plotly figure and one DT table freezes its widget libraries into
`_freeze/<stage>/libs/` and loads nothing from the network).

**Order in which the tags may be named.**

1. The two image folders hold 1.0.2 and pass both smoke scripts locally, Docker and Apptainer.
   A push to `main` lets CI build, test and publish `magic-r-de:1.0.2` and
   `magic-r-enrich:1.0.2` (the GHCR packages exist, so nothing has to be made public). Until
   then nothing names 1.0.2, and 1.0.1 stays published and unchanged.
2. Then the modules that use each image move to `1.0.2` together (`TXIMPORT`, `DESEQ2`,
   `DE_PLOTS`; `PATHWAY`, `GSVA`, `WGCNA`, `STRING_PPI`), with their tests.
3. Then a magic-rnaseq release pins `1.0.2` in its modules, in its stage aliases' `container`
   lines and in its `assets/magic_kernels.json`, checked by the parity checker. A pipeline
   release never names an image version that is not published.

## License

MIT; see [LICENSE](LICENSE).
