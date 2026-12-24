# magic-r-sc

R single-cell tier image of the MaGIC notebook tier: R 4.5.3 with Bioconductor 3.22 for the
single-cell steps that run in R, and the Jupyter kernel and knitr engine of their stage notebooks.
Image: `ghcr.io/magic-analytics/magic-r-sc:1.0.0` (tag = `VERSION`). The image holds software
only; analysis code and notebooks live in `magic-modules`.

| Step | Packages |
|---|---|
| Doublets | scDblFinder |
| Ambient RNA | SoupX, celda (`decontX`) |
| ADT normalisation | dsb |
| Annotation | SingleR (with scrapper for `aggr.ref = TRUE`), celldex (label-to-Cell-Ontology mapping tables; no reference data) |
| Reference transfer, opt-in RPCA integration | Seurat 5 and SeuratObject, BPCells, glmGamPoi (SCTransform v2) |
| Composition | sccomp with precompiled Stan models (cmdstanr, CmdStan), speckle (`propeller`), edgeR, limma |
| Trajectories | monocle3, slingshot |
| `.h5ad` input and output | anndataR, rhdf5 |
| Figures and notebook widgets | ggplot2, ggrepel, ComplexHeatmap, plotly, DT, htmltools, base64enc |
| Notebook tier | IRkernel, knitr, rmarkdown, yaml, jsonlite, standalone Quarto 1.11.9 |

The image is built on the pinned micromamba base with its own lock, like `magic-r-de` and
`magic-r-enrich`; it is not built on `magic-r-sc-base`. It carries every direct pin of
`magic-r-sc-base` 1.0.0 at the same version except `rhdf5` (2.54.1 here, 2.56.1 there): the
single-cell packages on bioconda are Bioconductor 3.22, which needs `rhdf5` 2.54, OpenSSL 3,
ICU 78 and a GCC 14 toolchain for CmdStan, while `magic-r-sc-base` 1.0.0 is solved at OpenSSL 4,
ICU 79 and GCC 16. It passes every check of the R tier contract of `magic-r-sc-base` itself
(section "Tests").

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (505 packages in total, every one pinned by URL and md5; conda-forge and
bioconda, strict channel priority):

| conda package | version and build | channel |
|---|---|---|
| `r-base` | 4.5.3 `h502d0c9_4` | conda-forge |
| `bioconductor-anndatar` | 1.2.3 `r45hdfd78af_0` | bioconda |
| `bioconductor-rhdf5` | 2.54.1 `r45h882589e_0` | bioconda |
| `r-irkernel` | 1.3.2 `r45h785f33e_3` | conda-forge |
| `r-knitr` | 1.52 `r45hacb3a79_1` | conda-forge |
| `r-rmarkdown` | 2.32 `r45hacb3a79_1` | conda-forge |
| `r-ggplot2` | 4.0.5 `r45h9cad52b_1` | conda-forge |
| `r-yaml` | 2.3.12 `r45hddc5280_1` | conda-forge |
| `r-jsonlite` | 2.0.0 `r45hddc5280_2` | conda-forge |
| `procps-ng` | 4.0.8 `h1e8adbd_0` | conda-forge |
| `bioconductor-singlecellexperiment` | 1.32.0 `r45hdfd78af_0` | bioconda |
| `bioconductor-summarizedexperiment` | 1.40.0 `r45hdfd78af_0` | bioconda |
| `bioconductor-s4vectors` | 0.48.1 `r45h262fe30_0` | bioconda |
| `bioconductor-biocparallel` | 1.44.0 `r45ha27e39d_1` | bioconda |
| `r-matrix` | 1.7_6 `r45h235e1a0_1` | conda-forge |
| `r-data.table` | 1.18.6.1 `r45hbd9402d_1` | conda-forge |
| `bioconductor-scdblfinder` | 1.24.10 `r45hdfd78af_0` | bioconda |
| `r-soupx` | 1.6.2 `r45hc72bb7e_3` | conda-forge |
| `bioconductor-celda` | 1.26.0 `r45ha27e39d_0` | bioconda |
| `bioconductor-limma` | 3.66.0 `r45h01b2380_0` | bioconda |
| `r-mclust` | 6.1.4 `r45haa7e9bf_1` | conda-forge |
| `r-magrittr` | 2.0.5 `r45hddc5280_1` | conda-forge |
| `bioconductor-singler` | 2.12.0 `r45ha27e39d_0` | bioconda |
| `bioconductor-scrapper` | 1.4.0 `r45ha27e39d_0` | bioconda |
| `bioconductor-celldex` | 1.20.0 `r45hdfd78af_0` | bioconda |
| `r-seurat` | 5.5.1 `r45h3697838_0` | conda-forge |
| `r-seuratobject` | 5.4.0 `r45hfa9885e_1` | conda-forge |
| `r-bpcells` | 0.3.1 `r45h707347c_1` | bioconda |
| `bioconductor-glmgampoi` | 1.22.0 `r45ha27e39d_0` | bioconda |
| `bioconductor-sccomp` | 2.2.0 `r45hdfd78af_0` | bioconda |
| `r-cmdstanr` | 0.9.0 `r45ha770c72_2` | conda-forge |
| `cmdstan` | 2.39.0 `hb03449c_1` | conda-forge |
| `bioconductor-speckle` | 1.10.0 `r45hdfd78af_0` | bioconda |
| `bioconductor-edger` | 4.8.2 `r45h262fe30_1` | bioconda |
| `r-monocle3` | 1.4.27 `r45hc52dbad_0` | bioconda |
| `bioconductor-slingshot` | 2.18.0 `r45hdfd78af_0` | bioconda |
| `bioconductor-complexheatmap` | 2.26.1 `r45hdfd78af_0` | bioconda |
| `r-ggrepel` | 0.9.8 `r45hfa9885e_1` | conda-forge |
| `r-htmltools` | 0.5.9 `r45hfa9885e_1` | conda-forge |
| `r-base64enc` | 0.1_6 `r45hddc5280_1` | conda-forge |
| `r-dt` | 0.34.0 `r45hacb3a79_2` | conda-forge |
| `r-plotly` | 4.12.1 `r45hacb3a79_1` | conda-forge |

One R package comes from outside conda: **dsb 2.0.1**, which has no conda build for R 4.5. The
Dockerfile installs its CRAN source release (pure R, no compiled code; licence CC0), pinned by
sha256 `305d5c30b5360182337d67e3f6cbc17271b85afe38d1e10771cca77d5f9402e8`. It tries
`https://cran.r-project.org/src/contrib/dsb_2.0.1.tar.gz` first and then
`https://cran.r-project.org/src/contrib/Archive/dsb/dsb_2.0.1.tar.gz` (where CRAN moves a release
when a newer one appears); whichever answers must match the same sha256. Its imports (limma,
mclust, magrittr) are direct pins of the lock.

Pins worth knowing:

- `r-cmdstanr` 0.9.0, not 1.0.0: cmdstanr 1.0.0 rejects the data list sccomp 2.2.0 passes to
  Stan ("Variable 'factor_parameter_dictionary' has columns of invalid type"), so every sccomp
  fit fails with it.
- `bioconductor-scrapper`: only suggested by SingleR, but `SingleR(..., aggr.ref = TRUE)` needs it.
- `bioconductor-glmgampoi`: SCTransform v2 (used for reference transfer) uses it when installed
  and otherwise falls back to a slower implementation.

Notable dependencies from the lock: `cmdstan` brings the conda GCC 14 toolchain, `make` and TBB
2023.0 (used at build time only, to compile the sccomp models); monocle3 brings GDAL 3.13
(`libgdal-core`), PROJ 9.8, sf, terra and spdep; `openssl` 3.6.5; `pandoc` 3.15 (a dependency of
`r-rmarkdown`; Quarto uses its own bundled pandoc).

**Not in the image:** the `Azimuth` package (no build for R 4.5; reference transfer is
`Seurat::FindTransferAnchors()` and `Seurat::MapQuery()` on an official Azimuth `ref.Rds`) and
`CellChat`.

### Python is present and never started

monocle3 (through `lme4`, `nloptr` and `nlopt`) and celldex (through
`bioconductor-data-packages`) bring Python 3.15 and numpy into `/opt/conda`. No step of this image
starts it: `anndataR` reads and writes `.h5ad` natively through `rhdf5`, and the `reticulate`
namespace (an import of anndataR, Seurat and monocle3) may load without initialising Python. The
check `python_never_started` loads every library and asserts that
`reticulate::py_available(initialize = FALSE)` is `FALSE`.

### Seurat in other steps

Seurat is in the image for reference transfer and the opt-in RPCA integration. `SoupX` and
`speckle` import Seurat, so loading either of them also loads the `Seurat` and `SeuratObject`
namespaces; neither needs a Seurat object. scDblFinder, celda, SingleR, celldex, sccomp,
monocle3, slingshot and anndataR do not load Seurat.

## sccomp: precompiled Stan models

The three Stan models of sccomp 2.2.0 (`glm_multi_beta_binomial`,
`glm_multi_beta_binomial_generate_data`, `glm_multi_beta_binomial_simulate_data`) are compiled
once at build time (`stan/compile_sccomp_models.R`, through sccomp's own `load_model()`):

- the executables in the package's own folder, `/opt/conda/lib/R/library/sccomp/stan/`;
- the model objects in `/opt/magic/stan_models/2.2.0/<model>.rds` (`MAGIC_STAN_MODELS`), saved
  with their variables, so that a fit runs neither the C++ compiler nor `stanc`.

Both folders are read-only and world-readable. **Every sccomp call must pass
`cache_stan_model = "/opt/magic/stan_models"`** (or `Sys.getenv("MAGIC_STAN_MODELS")`):
`sccomp_estimate()`, `sccomp_remove_outliers()`, `sccomp_replicate()`, `simulate_data()`.
sccomp's own default cache is a path fixed when its conda package was built
(`/home/conda/.sccomp_models`); without the argument sccomp would try to compile into its
read-only package folder. `CMDSTAN=/opt/conda/bin/cmdstan` is set in the image: cmdstanr needs it
even to run a compiled model.

Compiler flags: CmdStan's `make/local` gets `CXX` and `CC` (the conda compilers by full path) and
`CXXFLAGS += -march=x86-64-v3 -mtune=generic`. The models therefore use AVX2 and FMA and no
AVX-512, and **need an x86-64-v3 CPU** (AVX2; Intel Haswell, AMD Zen or newer); they never target
the build machine (`-march=native` is refused by the build). The build log prints `make/local`,
every compiler command line and the vector instruction counts of the three executables; the
check `stan_models_portable` repeats the count.

## Reference data

**The image bundles no data**: `/opt/magic/data/` is empty. The celldex reference datasets used
by SingleR are staged outside the image as `.rds` files and reach SingleR through a path:
`readRDS(path)` gives a `SummarizedExperiment` with the assay `logcounts` and the `colData`
columns `label.main` and `label.fine`, used with `SingleR(..., aggr.ref = TRUE)` (check
`singler_rds_offline`). The celldex package is installed for its label-to-Cell-Ontology mapping
tables (`system.file("mapping", package = "celldex")`, GPL-3 with the package) and so that the
staged files can be written with this image; no step calls it at run time, and loading it
reaches no network and writes nothing to `HOME`.

`magic-write-celldex-refs.R` (on `PATH`, `/opt/magic/bin/`) writes the references. It
**downloads** them, so it runs on a machine with network access, never in a pipeline task:

```bash
docker run --rm --network host -u "$(id -u):$(id -g)" -v "$OUT:/out" \
  ghcr.io/magic-analytics/magic-r-sc:1.0.0 magic-write-celldex-refs.R --outdir /out
```

It writes `hpca.rds`, `blueprint_encode.rds`, `monaco_immune.rds`, `immgen.rds` and
`mouse_rnaseq.rds` (version `2024-02-26` of each, the version the celldex 1.20.0 accessors read;
`--refs` and `--versions` choose others) with their assays in memory, and `MANIFEST.json` (version,
dimensions, label counts, md5). Downloads are cached under `<outdir>/.cache` (or `--cache_dir`),
never in the user's home. Each dataset has its own licence and citation terms.

## Quarto: the standalone release

`https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-amd64.tar.gz`
(sha256 `9d037baa3b38ffac7217edca1d2e53760b0fab4d5749220740a32056e03a1530`, checked by
`ADD --checksum`), unpacked in a separate build stage into `/opt/quarto`, first on `PATH`. No
`QUARTO_*` variable is set and the conda `quarto` package is not installed. R notebooks render
with the knitr engine (`engine: knitr`), which runs R through `Rscript` and never starts Python.

## Jupyter kernel

Kernel name `magic-r-sc`, display name **"MaGIC R scRNA-seq (magic-r-sc)"**. No Jupyter server
and no `jupyter` command are in the image, and the image registers no kernelspec of its own: the
kernelspec that names this image lives on the host that runs JupyterLab. IRkernel starts from a
connection file alone:

```bash
R --slave -e "IRkernel::main()" --args <connection file>
```

(check `irkernel_starts`). The `r-irkernel` conda package ships its generic kernelspec
`/opt/conda/share/jupyter/kernels/ir/kernel.json` (`display_name` `R`); nothing in the image
reads it.

## Environment contract

- `PATH=/opt/quarto/bin:/opt/magic/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `quarto`, `R`, `Rscript`, `bash` and `ps` resolve without `conda activate` and without the
  entrypoint.
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
- `OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`: one BLAS and OpenMP
  thread unless the caller sets more. Parallel steps ask for workers explicitly (`BPPARAM` of
  scDblFinder, `cores` of sccomp).
- `R_LIBS_USER=/.Rlibs` (does not exist), so `.libPaths()` is `/opt/conda/lib/R/library` only.
  `R_PROFILE_USER` and `R_ENVIRON_USER` point under `/opt/magic/nonexistent/`, which does not
  exist, so a `~/.Rprofile` or `~/.Renviron` never leaks in.
- `CMDSTAN=/opt/conda/bin/cmdstan` and `MAGIC_STAN_MODELS=/opt/magic/stan_models` (section
  "sccomp").
- `GDAL_DATA=/opt/conda/share/gdal`, `GDAL_DRIVER_PATH=/opt/conda/lib/gdalplugins`,
  `PROJ_DATA=/opt/conda/share/proj`, `UDUNITS2_XML_PATH=/opt/conda/share/udunits/udunits2.xml`:
  what the GDAL, PROJ and udunits activation scripts would set, for sf, terra and units (through
  monocle3).
- Default user `mambauser` (uid 57439); runs under any uid. Everything under `/opt` is owned by
  root, world-readable and not world-writable. Works on a read-only image with `--cleanenv` and
  `--no-home` under Apptainer.
- No package cache, no downloaded archive in any layer. Fontconfig cache built at build time.
- `MAMBA_ROOT_PREFIX=/opt/conda` and the other `MAMBA_*` variables come from the base image.

The conda activation scripts in `/opt/conda/etc/conda/activate.d/` (compilers, `r-base`,
`cmdstan`, GDAL, PROJ, udunits, GLib, libxml2) are never run; the variables above are the ones a
run needs.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

It runs under `/bin/sh`, offline, as a non-root uid, prints the lock to standard output and
contains no single quote. `tests/checks.sh` (check `lock_matches_image`) runs this same line.
Comparisons drop lines starting with `#` or `@` and sort the rest. dsb is not a conda package
and is not in the lock.

The lock was produced from `environment.yml` in a throwaway container of the micromamba base, as
root, with strict channel priority and `CONDA_OVERRIDE_ARCHSPEC=x86_64` (so that it does not
depend on the CPU of the machine that solves), and matched a `--dry-run` solve of the same file
package for package:

```bash
docker run --rm --network host -u 0 -e CONDA_OVERRIDE_ARCHSPEC=x86_64 \
  -v "$PWD/containers/magic-r-sc:/mnt/env:ro" --entrypoint /bin/bash \
  mambaorg/micromamba:2.10.0-debian13-slim -c \
  'micromamba install -y -n base --strict-channel-priority -f /mnt/env/environment.yml >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
  > containers/magic-r-sc/environment.lock.txt.new
```

## Tests

```bash
bash containers/magic-r-sc/tests/smoke.sh           [IMAGE_REF]   # Docker; CI runs this one only
bash containers/magic-r-sc/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer; local only
bash containers/magic-r-sc/tests/h5ad_roundtrip.sh  PYTHON_IMAGE [IMAGE_REF] [docker|apptainer]
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-r-sc:$(cat VERSION)`. Both smoke scripts
run `tests/checks.sh` inside the image: Docker with no network, a read-only root filesystem,
tmpfs `/tmp` and scratch, the caller's uid:gid and the entrypoint bypassed; Apptainer in one
`apptainer exec --cleanenv --no-home` on the read-only image with a scratch directory bound (set
`MAGIC_SMOKE_SCRATCH` to choose where it goes). One `PASS`/`FAIL` line per check:

| Check | What it proves |
|---|---|
| `path_without_activation` | tools on `PATH` with no activation; R 4.5 from an empty environment |
| `libraries_load` | every library in `LIBRARIES` (41) loads; versions printed |
| `read_only_non_root` | non-root; nothing under `/opt` (models included) writable, world-writable or unreadable; R starts with an unwritable `HOME` |
| `lock_matches_image` | the installed conda packages equal `environment.lock.txt` |
| `quarto_version` | standalone Quarto 1.11.9, first on `PATH`, also from an empty environment; no conda `quarto`, no `QUARTO_*` |
| `python_never_started` | every library loaded in one session; `reticulate::py_available(initialize = FALSE)` is `FALSE` |
| `thread_caps` | the three thread variables are 1 and R holds one thread after a BLAS call |
| `user_library_blocked` | `.libPaths()` holds only the image library; a package in `~/R`, a `~/.Rprofile` and a `~/.Renviron` are ignored |
| `read_h5ad_native` | `tests/fixtures/mock.h5ad` (written by `anndata` 0.14.0) read as `InMemoryAnnData`, `SingleCellExperiment` and `Seurat` equals `tests/fixtures/mock_expected.json`; Python not initialised |
| `irkernel_starts` | IRkernel started from a hand-written connection file (`kernel_name` `magic-r-sc`) answers with a ZeroMQ greeting; stopped with SIGTERM |
| `quarto_render_r` | `tests/notebook_r.qmd` (knitr engine, reads the fixture as a `SingleCellExperiment` with anndataR, draws a `ggplot2` figure) renders offline under the stage guardrail environment to one self-contained HTML; stand-in `python`, `python3` and `jupyter` commands are never called |
| `freeze_written` | the same render in a freeze project writes `_freeze/notebook_r/execute-results/html.json` (hash = md5 of the source) and `figure-html/` |
| `widgets_freeze` | `tests/notebook_widgets.qmd` (one plotly figure, one DT table) in a freeze project: the widget libraries are in `_freeze/notebook_widgets/libs/`, every script and stylesheet the freeze entry names is one of them, nothing loads from the network |
| `environment_contract` | `CMDSTAN` and `MAGIC_STAN_MODELS`; three model objects (variables saved) and three executables; `/opt/magic/data` empty; the celldex helper on `PATH`; PROJ, GDAL and udunits data found (an `sf` coordinate transform offline) |
| `stan_models_portable` | `make/local` sets `-march=x86-64-v3` and nothing native; the executables use AVX2/FMA and no AVX-512 (objdump) |
| `sccomp_no_compiler` | a small sccomp fit (estimate, outlier removal, test) from the precompiled models finds the enriched cell type; stand-in `make` and compiler commands are never called, a process sampler sees no compiler, `make` or `stanc`, no model or CmdStan file changes and nothing is written outside the task folder |
| `singler_rds_offline` | celldex loads offline without writing to `HOME`; a synthetic `SummarizedExperiment` reference written as `.rds` and read back from its path labels a synthetic query with `aggr.ref = TRUE` (main and fine labels) |
| `dsb_normalise` | `dsb::DSBNormalizeProtein()` on a synthetic ADT matrix with empty droplets |
| `transfer_anchors` | `FindTransferAnchors()` and `MapQuery()` on a synthetic SCT reference with a UMAP model; SCTransform v2 uses glmGamPoi |
| `repeatability_seed42` | on one small synthetic data set, scDblFinder, SoupX (`adjustCounts(roundToInt = TRUE)`), DecontX, sccomp, propeller and slingshot run twice at seed 42 with one thread and must give identical results; scDblFinder (`MulticoreParam(4, RNGseed = 42)`) and sccomp (`cores = 4`) also run twice with four threads and are compared with one thread (reported; identical in the measured build) |

After the checks, when a Python image is in the local Docker daemon
(`MAGIC_ROUNDTRIP_PYTHON_IMAGE`, default `ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0`),
both smoke scripts run the `.h5ad` round trip (`tests/h5ad_roundtrip.sh`; skipped in CI): Python
anndata writes a file with CSR `int32` counts in `X`, a `float32` layer, `obs` and `var` columns of
every kind anndata writes (categorical, float, integer, Boolean, nullable Boolean, nullable
integer, nullable string, object string), `obsm` and a flat `uns`; this image reads it with
anndataR as a `SingleCellExperiment` and as a `Seurat` object (anndataR's default mappings, and
`X` mapped to `counts`) and writes each back; Python reads every result and writes a slot-by-slot
table (`roundtrip_table.md`). Measured with anndata 0.14.0 and anndataR 1.2.3:

- Every `obs` and `var` column, the names, every `obsm` entry and every `uns` key come back with
  the same values (missing values included) in all four round trips.
- `X` comes back as `X` when it is mapped to `counts` both ways (`x_mapping = "counts"` in
  `read_h5ad()` and `write_h5ad()`); with the default mappings it comes back as `layers["X"]`
  and `X` is empty.
- Numeric matrices come back as `float64` (`X` was `int32`, the layer `float32`); nullable
  `Int32` columns come back as `Int64`; strings written with pandas' default string dtype come
  back with the plain string encoding (`string-array` instead of `nullable-string-array`).
- The Seurat route adds the `obs` columns `orig.ident`, `nCount_RNA` and `nFeature_RNA`; with
  `X` mapped to `counts` it also writes the same matrix as `layers["counts"]`.

Test documents and fixtures: `tests/notebook_r.qmd`, `tests/notebook_widgets.qmd` and their
`.params.yml`, `tests/fixtures/` (see `tests/fixtures/README.md`), `tests/r/` (the R scripts of
the checks), `tests/roundtrip/` (the round-trip scripts). The library list to extend when a
package is added is `LIBRARIES` in `tests/checks.sh`.

Measured (final build): image 3.29 GB (3,293,726,631 bytes, `docker image inspect`);
`/opt/conda` 2.8 GB, `/opt/quarto` 420 MB; the Apptainer `.sif` built from it 1.22 GB.

## Rebuild procedure (adding a package)

Run from `magic-containers/`. A tag that has been published is never rebuilt in place: bump
`VERSION` first if it was.

1. Choose each package to add, with one exact version from conda-forge or bioconda, and add it
   pinned (`channel::package=version`) to `environment.yml`.
2. Produce the new lock with the command of "Lock export command" into
   `environment.lock.txt.new`, and keep a `--dry-run` solve of the same file as a record.
   A full solve is used rather than `micromamba install --freeze-installed` into a container of
   the image: with this environment the freezing install failed to solve (it pinned the installed
   Python), so step 3 is what proves that no existing line moved.
3. Compare the old and new locks: every changed or removed line must be explained, and only the
   added packages may be new:
   ```bash
   grep -v '^[#@]' containers/magic-r-sc/environment.lock.txt     | sort > "$S/old.sorted"
   grep -v '^[#@]' containers/magic-r-sc/environment.lock.txt.new | sort > "$S/new.sorted"
   comm -23 "$S/old.sorted" "$S/new.sorted"   # lines that changed or vanished
   comm -13 "$S/old.sorted" "$S/new.sorted"   # lines that are new
   mv containers/magic-r-sc/environment.lock.txt.new containers/magic-r-sc/environment.lock.txt
   ```
4. Add the new libraries to `LIBRARIES` in `tests/checks.sh`.
5. Rebuild (host network: the default bridge has no DNS on the workstation):
   `docker build --network=host -t ghcr.io/magic-analytics/magic-r-sc:$(cat containers/magic-r-sc/VERSION) containers/magic-r-sc/`
6. Run both smoke tests; all checks must pass.
