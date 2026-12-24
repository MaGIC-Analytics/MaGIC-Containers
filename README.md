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
| [`magic-py-gpu-base`](containers/magic-py-gpu-base/README.md) | `1.1.0` | Python 3.13 with CuPy 14.2 and PyTorch 2.14 on the CUDA 12.9 runtime, AnnData 0.14, NumPy 2.4, pandas 3.0, SciPy, Matplotlib, ipykernel | Python GPU tier: notebook kernel `magic-py-gpu-base`; the base image of `magic-py-sc-core` and `magic-py-sc-downstream`; the GPU step and its stage render in the verification workflow of MaGIC-Workbench, which pins `1.0.0` | 11.2 GB | 1.11.9 | yes: kernelspec `magic-py-gpu-base` registered in the image | yes: CUDA 12.9 runtime, NVIDIA driver 575.57.08 or newer on the host |
| [`magic-r-sc-base`](containers/magic-r-sc-base/README.md) | `1.0.0` | R 4.5.3 with anndataR 1.2.3 and rhdf5 (native `.h5ad`), IRkernel 1.3.2, knitr, rmarkdown, ggplot2, yaml, jsonlite; no Python | R single-cell tier: notebook kernel `magic-r-sc-base`; the R step and its stage render in the verification workflow; default container of `QUARTO_STAGE` | 2.24 GB | 1.11.9 | yes: IRkernel (the kernelspec is deployed on the host) | no |
| [`magic-quarto-assemble`](containers/magic-quarto-assemble/README.md) | `1.0.0` | Quarto, `jq`, `procps-ng`; deliberately no R, no Python, no Jupyter | `QUARTO_ASSEMBLE` (report assembly from frozen stage results); `magic-render --assemble` | 548 MB | 1.11.9 | no | no |
| [`magic-r-de`](containers/magic-r-de/README.md) | `1.0.2` | R 4.5.3 / Bioconductor 3.22: tximport, DESeq2, apeglm, ashr, limma, ComplexHeatmap and plotting packages; IRkernel 1.3.2, knitr, rmarkdown, plotly, DT; no Python | `TXIMPORT`, `DESEQ2`, `DE_PLOTS` (magic-rnaseq) and their stage notebooks; notebook kernel `magic-r-de` | 2.52 GB | 1.11.9 | yes: IRkernel (the kernelspec is deployed on the host) | no |
| [`magic-r-enrich`](containers/magic-r-enrich/README.md) | `1.0.2` | R 4.5.3 / Bioconductor 3.22: fgsea, clusterProfiler, enrichplot, GSVA, WGCNA, igraph, ggraph; bundled MSigDB 2026.1 and STRING v12.0 tables; IRkernel 1.3.2, knitr, rmarkdown, plotly, DT | `PATHWAY`, `GSVA`, `WGCNA`, `STRING_PPI` (magic-rnaseq) and their stage notebooks; notebook kernel `magic-r-enrich` | 3.40 GB | 1.11.9 | yes: IRkernel (the kernelspec is deployed on the host) | no |
| [`magic-r-report`](containers/magic-r-report/README.md) | `1.0.0` | Quarto with R 4.5.3, knitr, rmarkdown, DT, plotly | `QUARTO_REPORT` (the single-page report of magic-rnaseq 1.0.0; magic-rnaseq 1.1.0 does not use it) | 2.24 GB | 1.11.9 | no | no |
| [`cellranger`](containers/cellranger/README.md) | `11.0.0-1` | 10x Genomics Cell Ranger 11.0.0 (with its bundled STAR, samtools and Python) and `procps-ng`; usage data switched off | pipeline steps that run Cell Ranger (`count`, `buildref`); **local build only** | 3.29 GB | no | no | no |
| [`split-pipe`](containers/split-pipe/README.md) | `1.9.0-1` | Parse Biosciences split-pipe 1.9.0 with Python 3.12, scanpy, STAR 2.7.11b, samtools 1.24, `pigz`, `procps-ng` | pipeline steps that run split-pipe (`mkref`, `all`, `comb`); **local build only** | 1.67 GB | no | no | no |
| [`magic-r-sc`](containers/magic-r-sc/README.md) | `1.0.0` | R 4.5.3 / Bioconductor 3.22 single-cell: scDblFinder, SoupX, celda, dsb, SingleR, celldex (mapping tables only), Seurat 5 with BPCells and glmGamPoi, sccomp with precompiled Stan models (x86-64-v3), speckle, monocle3, slingshot, anndataR; IRkernel 1.3.2, knitr, rmarkdown, plotly, DT; Python present as a dependency and never started | magic-scrnaseq: the R single-cell steps and their stage notebooks; notebook kernel `magic-r-sc` | 3.29 GB | 1.11.9 | yes: IRkernel (the kernelspec is deployed on the host) | no |
| [`magic-py-cellbender`](containers/magic-py-cellbender/README.md) | `1.0.0` | CellBender 0.4.0 with PyTorch 2.14.1 on the CUDA 12.9 runtime, Python 3.13; no kernel | ambient RNA removal (`cellbender remove-background`) in magic-scrnaseq | 10.7 GB | no | no | yes: CUDA 12.9 runtime, NVIDIA driver 575.57.08 or newer on the host; kernels for sm_80, sm_86, sm_120 |
| [`magic-py-tidesurf`](containers/magic-py-tidesurf/README.md) | `1.0.0` | tidesurf 0.4.0 (hash-pinned PyPI wheel) with pysam 0.24.1, Python 3.13 | spliced and unspliced counts from Cell Ranger BAM files for RNA velocity in magic-scrnaseq | 849 MB | no | no | no |
| [`magic-py-sc-core`](containers/magic-py-sc-core/README.md) | `1.0.0` | on `magic-py-gpu-base` 1.1.0: RAPIDS 26.12 (cuDF, cuML, cuGraph, cuVS) with rapids-singlecell 0.18.1, scanpy 1.12.5, scvi-tools 1.5.3, scib-metrics 0.6.3 on CPU JAX, CellTypist 1.7.1 (no model), Scrublet, DoubletDetection, harmonypy, muon, plotly, itables; Cell Ontology mapping, cell-cycle and orthologue tables in `/opt/magic/data` | single-cell GPU tier of magic-scrnaseq: QC, doublets, integration, clustering, annotation | 16.6 GB | 1.11.9 (from the base) | yes: kernelspec `magic-py-sc-core` registered in the image | yes: CUDA 12.9 runtime, NVIDIA driver 575.57.08 or newer on the host; RAPIDS imports without a device |
| [`magic-py-sc-downstream`](containers/magic-py-sc-downstream/README.md) | `1.0.0` | on `magic-py-gpu-base` 1.1.0: decoupler 2.3.1, LIANA+ 2.1.2, scVelo 0.3.4, CellRank 2.4.0, inferCNVpy 0.7.0, scirpy 0.26.1, Dandelion 1.0.2 with IgBLAST 1.22.0 and BLAST 2.17.0, plotly, itables; PROGENy, CollecTRI, MSigDB hallmark, OGRDB germline and orthologue tables in `/opt/magic/data` | single-cell downstream tier of magic-scrnaseq: programs, communication, velocity, CNV, VDJ | 13.2 GB | 1.11.9 (from the base) | yes: kernelspec `magic-py-sc-downstream` registered in the image | no RAPIDS; the base's CUDA 12.9 runtime (CuPy, PyTorch) |
| [`magic-py-popv`](containers/magic-py-popv/README.md) | `1.0.0` | popV 0.6.1 on Python 3.12 with CPU-only TensorFlow 2.17.1 (OnClass), PyTorch 2.14.1 on the CUDA 12.9 runtime (scVI, scANVI), scvi-tools 1.5.3, AnnData 0.12 and CellTypist; no model and no ontology file (staged outside the image) | the popV annotation step of magic-scrnaseq | 13.1 GB | no | no | yes: CUDA 12.9 runtime for PyTorch and XGBoost, NVIDIA driver 575.57.08 or newer on the host; runs on the CPU without a GPU |

`cellranger` and `split-pipe` hold vendor software that may not be redistributed. CI never
builds them and they are never pushed to any registry: each is built on a machine that holds
the vendor's release archive (given to the build from outside the repository), converted to
an Apptainer image file, and staged by an operator in the site's Apptainer image library (the
`apptainer.libraryDir` of the private site configuration). Their READMEs give the build and
conversion commands.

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
  requirements.pip.lock.txt  only where a package comes from PyPI: every such package by version and sha256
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
1.0.2), and the single-cell images `magic-py-sc-core`, `magic-py-sc-downstream` and
`magic-r-sc`, are tier images; `magic-quarto-assemble` builds the report from the frozen
notebook results and runs no code. A tier image therefore carries, besides its analysis packages, a
kernel (ipykernel or IRkernel), the notebook engine (Jupyter or knitr), and Quarto in
`/opt/quarto`, and its smoke tests prove that a kernel starts and that a stage notebook renders
into a freeze entry.

A pipeline release pins its tier images, with their versions, in `assets/magic_kernels.json`.
The tools in [MaGIC-Workbench](https://github.com/MaGIC-Analytics/MaGIC-Workbench) deploy those
exact images as kernels on a cluster's shared storage (the same image file that Nextflow uses),
start JupyterLab sessions with only those kernels, and re-render a notebook in its tier image.
Its parity checker keeps the versions in the kernels file equal to the pipeline's `container`
settings. How a pipeline adopts this: `docs/pipeline_adoption.md` in MaGIC-Workbench.

## Packages from PyPI

Four images install packages from PyPI, each from its own `requirements.pip.lock.txt`:

| Image | Packages from PyPI |
|---|---|
| `magic-py-tidesurf` | 1: tidesurf |
| `magic-py-sc-core` | 7: rapids-singlecell, scib-metrics with CPU jax, jaxlib and chex, doubletdetection, scikit-misc |
| `magic-py-sc-downstream` | 14: decoupler, liana, cellrank with pygpcca, infercnvpy, scirpy, sc-dandelion, airr, changeo, presto, and four small dependencies of theirs |
| `magic-py-popv` | 10: popv, onclass, scvi-tools, tensorflow-cpu with tensorboard, protobuf and libclang, faiss-cpu, scikit-misc, huggingface |

`split-pipe` installs one wheel that its own build stage makes from the vendor's archive, with
no package index. The rules:

- **conda-forge or bioconda first.** PyPI only when no conda package exists or the conda
  package cannot be installed beside the rest of the environment; the image README names each
  PyPI package and that reason.
- **A second lock file** beside `environment.lock.txt`: `requirements.pip.lock.txt`, one line
  per package that pip installs, pinned with `==` and followed by the `--hash=sha256:` of each
  file used; a comment above the line names the file and its size. Every dependency that
  conda provides stays in the conda lock; a dependency that exists only on PyPI has its own
  line. The image README records how the lock is written.
- **Installed in its own `RUN` layer, directly after the conda layer,** by the environment's own
  pip (`/opt/conda/bin/python -m pip install`) with `--no-deps --require-hashes
  --only-binary=:all:` and `PIP_NO_CACHE_DIR=1`, the lock bind-mounted: wheels only, no
  dependency that a lock does not list, no cache left in the layer.
- **A source archive only when PyPI has no wheel, and only for pure Python.** Such packages
  are named one by one in `--no-binary` and built with `--no-build-isolation`, so pip fetches
  no build tool (`magic-py-sc-downstream`: airr, changeo, presto, pyllist, distance).
- **The build fails unless `pip check` passes.** Where a requirement is met under another
  name (the RAPIDS conda packages in `magic-py-sc-core`, `tensorflow-cpu` for `tensorflow` in
  `magic-py-popv`), `tests/pip_check_filtered.py` accepts the lines of an explicit map and
  fails on any other.
- **The smoke test** repeats that check, compares the installed packages with the pip lock
  (`pip_lock_matches_image`) and imports the packages with no network.
- **`PYTHONNOUSERSITE=1` stays set** in the image, so nothing from a user's site-packages can
  shadow the package.

The R images have no pip and need none.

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

**Order in which the tags were named.** A pipeline release never names an image version that
is not published, so a new tag is taken up in this order:

1. CI built, tested and published `magic-r-de:1.0.2` and `magic-r-enrich:1.0.2` from `main`,
   after both smoke scripts passed with Docker and Apptainer. 1.0.1 stays published and
   unchanged.
2. The modules that use each image moved to `1.0.2` together (`TXIMPORT`, `DESEQ2`,
   `DE_PLOTS`; `PATHWAY`, `GSVA`, `WGCNA`, `STRING_PPI`), with their tests.
3. magic-rnaseq 1.1.0 pins `1.0.2` in its modules, in its stage aliases' `container` lines and
   in its `assets/magic_kernels.json`, checked by the parity checker.

## License

MIT; see [LICENSE](LICENSE).
