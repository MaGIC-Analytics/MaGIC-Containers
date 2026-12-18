# magic-r-de

R 4.5 / Bioconductor 3.22 image for the magic modules `TXIMPORT`, `DESEQ2` and `DE_PLOTS`,
and a tier image of the MaGIC notebook tier: the stage notebooks of those steps render in it
(knitr engine, standalone Quarto 1.11.9, plotly and DT htmlwidgets), and the Jupyter kernel of
the same name (IRkernel) runs in it when an analyst reopens them.
Image: `ghcr.io/magic-analytics/magic-r-de:1.0.2` (tag = `VERSION`; changes at the end).
The image holds packages only; the analysis scripts live in `magic-modules` (each module's
`templates/`).

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (249 packages in total, every one pinned by URL and md5):

| conda package | version and build | channel | R library |
|---|---|---|---|
| `r-base` | 4.5.3 `hd9d65d3_7` | conda-forge | R 4.5.3 |
| `bioconductor-tximport` | 1.38.2 `r45hdfd78af_0` | bioconda | tximport |
| `bioconductor-deseq2` | 1.50.2 `r45ha27e39d_0` | bioconda | DESeq2 |
| `bioconductor-summarizedexperiment` | 1.40.0 `r45hdfd78af_0` | bioconda | SummarizedExperiment (called as `SummarizedExperiment::` by `deseq2.R`) |
| `bioconductor-s4vectors` | 0.48.1 `r45h262fe30_0` | bioconda | S4Vectors (called as `S4Vectors::` by `deseq2.R`) |
| `bioconductor-biocparallel` | 1.44.0 `r45ha27e39d_1` | bioconda | BiocParallel (called as `BiocParallel::` by `deseq2.R`) |
| `bioconductor-apeglm` | 1.32.0 `r45ha27e39d_0` | bioconda | apeglm |
| `r-ashr` | 2.2_63 `r45h3697838_3` | conda-forge | ashr |
| `bioconductor-limma` | 3.68.5 `r45h262fe30_0` | bioconda | limma |
| `bioconductor-complexheatmap` | 2.26.1 `r45hdfd78af_0` | bioconda | ComplexHeatmap |
| `r-circlize` | 0.4.18 `r45hc72bb7e_0` | conda-forge | circlize |
| `r-ggplot2` | 4.0.5 `r45h9cad52b_0` | conda-forge | ggplot2 |
| `r-ggrepel` | 0.9.8 `r45h3697838_0` | conda-forge | ggrepel |
| `r-ggvenndiagram` | 1.5.7 `r45hc72bb7e_0` | conda-forge | ggVennDiagram |
| `r-upsetr` | 1.4.1 `r45hc72bb7e_0` | conda-forge | UpSetR |
| `r-data.table` | 1.18.6.1 `r45hbd9402d_0` | conda-forge | data.table |
| `r-jsonlite` | 2.0.0 `r45hddc5280_2` | conda-forge | jsonlite |
| `r-optparse` | 1.9.1 `r45hacb3a79_0` | conda-forge | optparse |
| `r-rcolorbrewer` | 1.1_3 `r45h785f33e_4` | conda-forge | RColorBrewer |
| `r-scales` | 1.4.0 `r45hc72bb7e_1` | conda-forge | scales |
| `r-ragg` | 1.5.2 `r45h9f1dc4d_0` | conda-forge | ragg |
| `procps-ng` | 4.0.6 `h3cf9a74_1` | conda-forge | (`ps`, needed by Nextflow's task wrapper) |
| `r-irkernel` | 1.3.2 `r45h785f33e_3` | conda-forge | IRkernel (the Jupyter kernel) |
| `r-knitr` | 1.52 `r45hacb3a79_1` | conda-forge | knitr (the notebook engine) |
| `r-rmarkdown` | 2.32 `r45hacb3a79_1` | conda-forge | rmarkdown |
| `r-yaml` | 2.3.12 `r45hddc5280_1` | conda-forge | yaml (a stage notebook reads its parameters file) |
| `r-htmltools` | 0.5.9 `r45hfa9885e_1` | conda-forge | htmltools |
| `r-base64enc` | 0.1_6 `r45h54b55ab_0` | conda-forge | base64enc |
| `r-dt` | 0.34.0 `r45hc72bb7e_1` | conda-forge | DT (interactive tables) |
| `r-plotly` | 4.12.1 `r45hc72bb7e_0` | conda-forge | plotly (interactive figures) |

Every R package the module templates load with `library()` or call as `pkg::` is a direct entry
(checked for 1.0.1; base and recommended R packages excepted). The three Bioconductor
infrastructure packages were added in 1.0.1 at the versions already locked: the lock file did
not change. `r-base64enc` was already locked at 0.1_6 and is a direct pin since 1.0.2.

Notable dependencies of the notebook packages: `r-htmlwidgets` 1.6.4 `r45h9cad52b_5`,
`r-crosstalk` 1.2.2, `r-pbdzmq` 0.3_14 and `zeromq` 4.3.5 (the kernel's messaging),
`r-httr` 1.4.9 and `r-openssl` 2.6.0 (required by every conda-forge build of `r-plotly`), and
`pandoc` 3.15 `ha770c72_0` (a dependency of `r-rmarkdown`; Quarto uses its own bundled pandoc).
The image holds no Python and no `jupyter` command (check `no_python`).

### Lock lines that differ from 1.0.1

Against the 1.0.1 lock, 1.0.2 adds 42 packages and changes exactly six lines, all of them system
libraries of the TLS and HTTP stack. Every `r-openssl` build on conda-forge needs
`openssl` below 4, and 1.0.1 held `openssl` 4.1.1, so `openssl` and the libraries built against
it moved together:

| package | 1.0.1 | 1.0.2 |
|---|---|---|
| `openssl` | 4.1.1 `h781a0a9_0` | 3.6.5 `h781a0a9_0` |
| `libcurl` | 8.23.0 `h7d1792d_1` | 8.24.0 `h4c5f8ca_0` |
| `curl` | 8.23.0 `h7d1792d_1` | 8.24.0 `h4c5f8ca_0` |
| `krb5` | 1.22.3 `hb05ad87_1` | 1.22.3 `hcdfc7bb_1` |
| `libnghttp2` | 1.71.0 `he03f0d0_1` | 1.71.0 `hc5e5977_1` |
| `libssh2` | 1.11.1 `h2c64611_3` | 1.11.1 `h1814cea_3` |

Every other line of the 1.0.1 lock, among them `r-base`, every R and Bioconductor package and
the numerical libraries (OpenBLAS 0.3.34, `libblas`, `liblapack`, `libgfortran`, `libgomp`), is
byte-identical in the 1.0.2 lock (URL and md5), and the R packages installed in both images
have the same versions. `openssl` 3.6.5 and the `krb5`, `libnghttp2` and `libssh2` builds are
the ones `magic-r-enrich` already carries; `libcurl` and `curl` are 8.24.0 here and 8.23.0
there.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest; linux/amd64 manifest `sha256:fd932cb5baacb572f3c41e9230c5b0cef4a7b26c211f1e247197adda3898fd00`).
Fonts come with `r-base` (`fonts-conda-ecosystem`: DejaVu Sans Mono, Inconsolata, Source Code Pro,
Ubuntu); the fontconfig cache is built into the image at build time.

## Quarto: the standalone release

`https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-amd64.tar.gz`
(sha256 `9d037baa3b38ffac7217edca1d2e53760b0fab4d5749220740a32056e03a1530`, checked by
`ADD --checksum`), unpacked in a separate build stage into `/opt/quarto`; the same release and
build stage as `magic-r-sc-base`. It finds its bundled deno, pandoc, dart-sass, esbuild and
typst from its own location, so no `QUARTO_*` variable is set and nothing depends on conda
activation. The conda `quarto` package is not installed. Stage notebooks render with the knitr
engine (`engine: knitr` in the front matter), which runs R through `Rscript` on `PATH` and never
looks for Python (check `quarto_render_r`). In a project with `execute: freeze: true`, the
plotly and DT libraries of a page are written into the page's freeze entry,
`_freeze/<stage>/libs/`, and nothing is loaded from the network (check `widgets_freeze`).

## Jupyter kernel

No Jupyter server and no `jupyter` command are in the image, and the image registers no
kernelspec of its own: the kernelspec that names this image lives on the host that runs
JupyterLab. IRkernel starts from a connection file alone:

```bash
R --slave -e "IRkernel::main()" --args <connection file>
```

(check `irkernel_starts`). The `r-irkernel` conda package ships its generic kernelspec
`/opt/conda/share/jupyter/kernels/ir/kernel.json` (`display_name` `R`); nothing in the image
reads it. A kernel runs with the image's `R_LIBS_USER`, unless the kernelspec sets its own.

## Environment contract

- `PATH=/opt/quarto/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `quarto`, `R`, `Rscript`, `bash` and `ps` resolve without `conda activate` and without the
  entrypoint.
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
  workstation), on top of the parallelism a module asks for, so multi-process R tasks (several
  R tasks of one run share a node) would oversubscribe a shared cluster node. With the caps a
  task uses only what its module requests (`task.cpus`). MKL is not in the image;
  `MKL_NUM_THREADS` keeps the cap if an MKL BLAS ever replaces OpenBLAS. Check `thread_caps`: the three variables are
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

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

It runs under `/bin/sh`, offline, as a non-root uid, prints the lock to standard output and
contains no single quote. `tests/checks.sh` (check `lock_matches_image`) runs this same line.
Comparisons drop lines starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-r-de/tests/smoke.sh           [IMAGE_REF]   # Docker; CI runs this one only
bash containers/magic-r-de/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer; local only
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-r-de:$(cat VERSION)`. Both run
`tests/checks.sh` inside the image and print one `PASS`/`FAIL` line per check. Docker: no
network, read-only root filesystem, tmpfs `/tmp` and scratch, caller's uid:gid, entrypoint
bypassed. Apptainer: one `apptainer exec --cleanenv --no-home docker-daemon:<image>:<tag>` with
`tests/`, the lock file and a scratch directory bound explicitly; scratch and Apptainer cache
under `${MAGIC_SMOKE_SCRATCH:-<workspace>/.nfx-home/smoke_apptainer}`. The library list to
extend when a package is added is `LIBRARIES` in `tests/checks.sh` (it lives nowhere else).

| Check | What it proves |
|---|---|
| `path_without_activation` | `R`, `Rscript`, `bash`, `ps`, `micromamba` and `quarto` on `PATH` with no activation; R 4.5 from an empty environment |
| `libraries_load` | every library in `LIBRARIES` loads (the analysis packages, IRkernel, knitr, rmarkdown, yaml, htmltools, base64enc, DT, plotly) |
| `read_only_non_root` | non-root, nothing under `/opt` writable or unreadable, R starts with an unwritable `HOME` |
| `lock_matches_image` | the installed packages equal `environment.lock.txt` |
| `thread_caps` | the three thread variables are 1 and R holds one thread after a BLAS call |
| `graphics_headless` | ggplot2, ggrepel, ragg and ComplexHeatmap draw PNG and PDF with real text and no font or display warning |
| `deseq2_micro_run` | DESeq2 with ashr and apeglm shrinkage, the gene-wise dispersion fallback and design `~ 1` on a simulated data set |
| `quarto_version` | standalone Quarto 1.11.9, also from an empty environment, first on `PATH`; no conda `quarto`, no `QUARTO_*` |
| `no_python` | no `python`, `python3` or `jupyter` on `PATH` or under `/opt/conda/bin`; no `python` package in the lock |
| `irkernel_starts` | IRkernel started from a hand-written connection file (five free ports, `tcp`, `hmac-sha256`, `kernel_name` `magic-r-de`) listens on its shell port and answers with a ZeroMQ greeting; stopped with SIGTERM |
| `quarto_render_r` | `tests/notebook_r.qmd` (Jupytext-stable front matter with `engine: knitr` and a `kernelspec` block; reads `notebook_r.params.yml` with `yaml`, fits DESeq2 to a simulated matrix, draws a `ggplot2` figure) renders offline under the stage guardrail environment (`HOME`, `TMPDIR` and `XDG_*` in hidden folders of the render directory) to one self-contained HTML; stand-in `python`, `python3` and `jupyter` commands first on `PATH` must never be called |
| `freeze_written` | the same render in a project with `execute: freeze: true` writes `_freeze/notebook_r/execute-results/html.json` whose `hash` is the md5 of the source, and `_freeze/notebook_r/figure-html/` |
| `widgets_freeze` | `tests/notebook_widgets.qmd` (one `plotly` figure, one `DT` table) renders in a freeze project into `_freeze/notebook_widgets/`: the `hash` is the md5 of the source, `libs/` holds the htmlwidgets, plotly, DataTables, crosstalk and jQuery libraries, every script and stylesheet `html.json` names is one of those files, its markdown holds both widgets, and neither `html.json` nor the rendered HTML loads a script or stylesheet from the network |

Test documents: `tests/notebook_r.qmd`, `tests/notebook_widgets.qmd` and their `.params.yml`
files.

Measured (`docker image ls`): 1.0.0 (2026-12-08) 1.85 GB; 1.0.1 (2026-12-11) 1.85 GB; 1.0.2
(2026-12-17) 2.52 GB (2,520,497,518 bytes, `docker image inspect`): `/opt/conda` 1,992 MB,
`/opt/quarto` 420 MB.

## Rebuild procedure (adding a package)

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-r-de:$(cat containers/magic-r-de/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`).
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.

1. Choose each package to add, with one exact version from conda-forge or bioconda.
2. Add each spec, pinned (`channel::package=version`), to `environment.yml`.
3. Dry-run solve and keep the output (record only; the lock below decides what is installed):
   ```bash
   docker run --rm --network host -v "$PWD/containers/magic-r-de/environment.yml:/tmp/environment.yml:ro" \
     mambaorg/micromamba:2.10.0-debian13-slim micromamba create --dry-run -n solve -f /tmp/environment.yml
   ```
4. Regenerate the lock **without re-solving the existing pins** (the add-a-package procedure):
   in a throwaway container of the current image, as root, install the new specs with
   `--freeze-installed`, then print the lock with the lock export command:
   ```bash
   docker run --rm --network host -u 0 --entrypoint /bin/sh "$IMG" -c \
     'micromamba install -n base -y --freeze-installed -c conda-forge -c bioconda "<channel>::<package>=<version>" >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-r-de/environment.lock.txt.new
   grep -v '^[#@]' containers/magic-r-de/environment.lock.txt     | sort > "$S/old.sorted"
   grep -v '^[#@]' containers/magic-r-de/environment.lock.txt.new | sort > "$S/new.sorted"
   comm -23 "$S/old.sorted" "$S/new.sorted" | wc -l   # must be 0: no existing line changed or vanished
   comm -13 "$S/old.sorted" "$S/new.sorted"           # the added packages only
   mv containers/magic-r-de/environment.lock.txt.new containers/magic-r-de/environment.lock.txt
   ```
   If the install fails, or the first `comm` count is not 0, a new package needs an existing
   pin to move: stop. This procedure only adds packages; it never moves an existing pin.
   (Tried on 2026-12-08 on `magic-r-report` with `conda-forge::r-praise=1.0.0`: 0 lines
   changed, one line added.)

   The 1.0.2 lock is the one exception (see "Lock lines that differ from 1.0.1"): `r-plotly`
   cannot be added with `openssl` 4.1.1 in place, so it was made in a throwaway container of
   `magic-r-de:1.0.1` with every package of the 1.0.1 lock pinned to its exact build except
   `openssl`, `libcurl`, `curl`, `krb5`, `libnghttp2` and `libssh2`:
   ```bash
   git show 3145f41:containers/magic-r-de/environment.lock.txt > "$S/environment.lock.1.0.1.txt"   # the 1.0.1 lock
   grep '^https://' "$S/environment.lock.1.0.1.txt" \
     | sed -E 's#^https://conda\.anaconda\.org/([^/]+)/[^/]+/(.+)-([^-]+)-([^-]+)\.(conda|tar\.bz2)\#.*$#\1::\2==\3=\4#' \
     | grep -vE '::(openssl|libcurl|curl|krb5|libnghttp2|libssh2)==' > "$S/pins.txt"     # 201 exact pins
   docker run --rm --network host -u 0 -v "$S/pins.txt:/mnt/magic-pins/pins.txt:ro" --entrypoint /bin/sh \
     ghcr.io/magic-analytics/magic-r-de:1.0.1 -c \
     'micromamba install -n base -y --strict-channel-priority -c conda-forge -c bioconda --file /mnt/magic-pins/pins.txt "conda-forge::r-irkernel=1.3.2" "conda-forge::r-knitr=1.52" "conda-forge::r-rmarkdown=2.32" "conda-forge::r-yaml=2.3.12" "conda-forge::r-dt=0.34.0" "conda-forge::r-htmltools=0.5.9" "conda-forge::r-plotly=4.12.1" "conda-forge::r-base64enc=0.1_6" >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-r-de/environment.lock.txt.new
   ```
   The two `comm` lines above then gave 6 (the six libraries) and 48 (the six at their new
   builds and 42 added packages). A `--dry-run` solve of the same pins and specs in
   `mambaorg/micromamba:2.10.0-debian13-slim` gave the same 249 packages; with all 207 pins
   exact it finds no solution (`r-plotly` needs `r-httr`, which needs `r-openssl`, which needs
   `openssl` below 4).
5. Add the new libraries to `LIBRARIES` in `tests/checks.sh`.
6. Rebuild without cache (host network: the default bridge has no DNS on the workstation):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-r-de/`
7. Run both smoke tests; all checks must pass. Then re-run the nf-test suites of the
   modules that use the image (`TXIMPORT`, `DESEQ2`, `DE_PLOTS` in `magic-modules`) on the new
   tag, with `--ci` so that a changed snapshot fails.

## Changes

- `1.0.0` (2026-12-08; on GHCR since 2026-12-11): first release.
- `1.0.1` (2026-12-11): `OMP_NUM_THREADS`, `OPENBLAS_NUM_THREADS` and `MKL_NUM_THREADS` set to `1`
  in the image `ENV`; `bioconductor-summarizedexperiment` 1.40.0, `bioconductor-s4vectors` 0.48.1
  and `bioconductor-biocparallel` 1.44.0 become direct pins of `environment.yml`. Same package set
  as 1.0.0: `environment.lock.txt` is unchanged and the package export of the image equals 1.0.0's.
- `1.0.2` (2026-12-17): a tier image of the notebook tier. Standalone Quarto 1.11.9 in
  `/opt/quarto`, first on `PATH`; `r-irkernel` 1.3.2, `r-knitr` 1.52, `r-rmarkdown` 2.32, `r-yaml`
  2.3.12, `r-htmltools` 0.5.9, `r-dt` 0.34.0 and `r-plotly` 4.12.1 added, `r-base64enc` 0.1_6
  (already locked) made a direct pin; 42 packages added to the lock. Six system-library lines
  differ from 1.0.1 (`openssl` 3.6.5, `libcurl` and `curl` 8.24.0, new builds of `krb5`,
  `libnghttp2` and `libssh2`; see "Lock lines that differ from 1.0.1"); every R and Bioconductor
  package and every numerical library is the 1.0.1 build. New checks `quarto_version`, `no_python`,
  `irkernel_starts`, `quarto_render_r`, `freeze_written` and `widgets_freeze`. No kernelspec is
  registered in the image; `R_LIBS_USER` and the rest of the environment contract are unchanged.
