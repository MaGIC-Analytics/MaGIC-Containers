# magic-r-sc-base

R single-cell base image of the MaGIC notebook tier: R 4.5.3 with `anndataR` and `rhdf5`,
IRkernel for interactive use, knitr and R Markdown for rendering, `ggplot2`, `yaml`, `jsonlite`
and standalone Quarto 1.11.9. Image: `ghcr.io/magic-analytics/magic-r-sc-base:1.0.0`
(tag = `VERSION`). The image holds software only; notebooks and analysis code live in
`magic-modules`.

**The image holds no Python.** There is no `python`, `python3` or `jupyter` command on `PATH`
or under `/opt/conda/bin`, and no conda `python` package. `.h5ad` input and output go through
`anndataR` and `rhdf5` (HDF5 bundled by `Rhdf5lib`), natively in R. `r-reticulate` is installed
only because `anndataR` depends on it; its namespace may load, but Python is never initialised
(check `read_h5ad_native`).

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (160 packages in total, every one pinned by URL and md5; conda-forge and
bioconda, strict channel priority):

| conda package | version and build | channel | R library |
|---|---|---|---|
| `r-base` | 4.5.3 `h06db8f6_9` | conda-forge | R 4.5.3 |
| `bioconductor-anndatar` | 1.2.3 `r45hdfd78af_0` | bioconda | anndataR |
| `bioconductor-rhdf5` | 2.56.1 `r45h55fe1e3_0` | bioconda | rhdf5 |
| `r-irkernel` | 1.3.2 `r45h785f33e_3` | conda-forge | IRkernel |
| `r-knitr` | 1.52 `r45hacb3a79_1` | conda-forge | knitr |
| `r-rmarkdown` | 2.32 `r45hacb3a79_0` | conda-forge | rmarkdown |
| `r-ggplot2` | 4.0.5 `r45h9cad52b_1` | conda-forge | ggplot2 |
| `r-yaml` | 2.3.12 `r45hddc5280_1` | conda-forge | yaml |
| `r-jsonlite` | 2.0.0 `r45hddc5280_2` | conda-forge | jsonlite |
| `procps-ng` | 4.0.8 `h1e8adbd_0` | conda-forge | (`ps`, needed by Nextflow's task wrapper) |

Notable dependencies from the lock: `bioconductor-rhdf5lib` 2.0.0 `r45h262fe30_0`,
`bioconductor-rhdf5filters` 1.24.1 `r45h55fe1e3_0`, `r-reticulate` 1.47.0 `r45hfa9885e_1`,
`r-matrix` 1.7_6 `r45h235e1a0_1`, `r-pbdzmq` 0.3_14 `r45h390064a_2`, `zeromq` 4.3.5
`h901266b_12`, `pandoc` 3.14 `ha770c72_1` (a dependency of `r-rmarkdown`; Quarto uses its own
bundled pandoc). `SingleCellExperiment` and `Seurat` are not installed; `anndataR` reads into
its own `InMemoryAnnData` and `HDF5AnnData` objects.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`.

## Quarto: the standalone release

`https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-amd64.tar.gz`
(sha256 `9d037baa3b38ffac7217edca1d2e53760b0fab4d5749220740a32056e03a1530`, checked by
`ADD --checksum`), unpacked in a separate build stage into `/opt/quarto`. It finds its bundled
deno, pandoc, dart-sass, esbuild and typst from its own location, so no `QUARTO_*` variable is
set and nothing depends on conda activation. The conda `quarto` package is not installed. R
notebooks render with the knitr engine (`engine: knitr` in the front matter), which runs R
through `Rscript` on `PATH` and never looks for Python (check `quarto_render_r`).

## Jupyter kernel

No Jupyter server and no `jupyter` command are in the image, and the image registers no
kernelspec of its own: the kernelspec that names this image lives on the host that runs
JupyterLab. IRkernel starts from a connection file alone:

```bash
R --slave -e "IRkernel::main()" --args <connection file>
```

(check `irkernel_starts`). The `r-irkernel` conda package ships its generic kernelspec
`/opt/conda/share/jupyter/kernels/ir/kernel.json` (`display_name` `R`); nothing in the image
reads it.

## Environment contract

- `PATH=/opt/quarto/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `quarto`, `R`, `Rscript`, `bash` and `ps` resolve without `conda activate` and without the
  entrypoint.
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
- `OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`: one BLAS and OpenMP
  thread unless the caller sets more.
- `R_LIBS_USER=/.Rlibs` (does not exist), so R adds no per-user library: `.libPaths()` is
  `/opt/conda/lib/R/library` only, and a package installed under `~/R/` is never found.
  `R_PROFILE_USER` and `R_ENVIRON_USER` point under `/opt/magic/nonexistent/`, which does not
  exist, so a `~/.Rprofile` or `~/.Renviron` never leaks in.
- Default user `mambauser` (uid 57439); runs under any uid. Everything under `/opt` is owned by
  root, world-readable and not world-writable. Works on a read-only image with `--cleanenv` and
  `--no-home` under Apptainer.
- No package cache, no downloaded archive in any layer (`micromamba clean -afy` in the install
  layer; the lock file is bind-mounted into the build, not copied). The install layer fails the
  build if a `python*` or `jupyter*` executable appears under `/opt/conda/bin`.
- Fontconfig cache built at build time, so plots need no writable cache directory.
- `MAMBA_ROOT_PREFIX=/opt/conda` and the other `MAMBA_*` variables come from the base image.

### Conda activation scripts

`/opt/conda/etc/conda/activate.d/` holds `activate-binutils_linux-64.sh`,
`activate-gcc_linux-64.sh`, `activate-gxx_linux-64.sh` (compiler variables; nothing is compiled
at run time), `activate-r-base.sh` (`R CMD javareconf`, `RSTUDIO_WHICH_R`; no Java, no RStudio)
and `libglib_activate.sh` (`XDG_DATA_DIRS`; GLib data lookup only). None is needed at run time
and none is baked into `ENV`.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

It runs under `/bin/sh`, offline, as a non-root uid, prints the lock to standard output and
contains no single quote. `tests/checks.sh` (check `lock_matches_image`) runs this same line.
Comparisons drop lines starting with `#` or `@` and sort the rest.

The first lock was produced from `environment.yml` in a throwaway container of the base image,
as root (strict channel priority), and matched a `--dry-run` solve of the same file package for
package:

```bash
docker run --rm --network host -u 0 -v "$PWD/containers/magic-r-sc-base/environment.yml:/mnt/env/environment.yml:ro" \
  --entrypoint /bin/bash mambaorg/micromamba:2.10.0-debian13-slim -c \
  'micromamba install -y -n base --strict-channel-priority -f /mnt/env/environment.yml >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
  > containers/magic-r-sc-base/environment.lock.txt
```

## Tests

```bash
bash containers/magic-r-sc-base/tests/smoke.sh           [IMAGE_REF]   # Docker; CI runs this one only
bash containers/magic-r-sc-base/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer; local only
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-r-sc-base:$(cat VERSION)`. Both run
`tests/checks.sh` inside the image: Docker with no network, a read-only root filesystem, tmpfs
`/tmp` and scratch, the caller's uid:gid and the entrypoint bypassed; Apptainer in one
`apptainer exec --cleanenv --no-home` on the read-only image with a scratch directory bound
(set `MAGIC_SMOKE_SCRATCH` to choose where it goes). One `PASS`/`FAIL` line per check:

| Check | What it proves |
|---|---|
| `path_without_activation` | tools on `PATH` with no activation; R 4.5 from an empty environment |
| `libraries_load` | `anndataR`, `rhdf5`, `IRkernel`, `knitr`, `rmarkdown`, `ggplot2`, `yaml`, `jsonlite` load; versions printed |
| `read_only_non_root` | non-root, nothing under `/opt` writable or unreadable, R starts with an unwritable `HOME` |
| `lock_matches_image` | the installed packages equal `environment.lock.txt` |
| `quarto_version` | standalone Quarto 1.11.9, also from an empty environment; no conda `quarto`, no `QUARTO_*` |
| `no_python` | no `python`, `python3` or `jupyter` on `PATH` or under `/opt/conda/bin`; no `python` package in the lock |
| `thread_caps` | the three thread variables are 1 |
| `user_library_blocked` | `R_LIBS_USER` is `/.Rlibs`; `.libPaths()` holds only the image library; a package installed in the default per-user library under `$HOME/R`, a `~/.Rprofile` and a `~/.Renviron` are all ignored |
| `read_h5ad_native` | `tests/fixtures/mock.h5ad` (written by `anndata` 0.14.0) read with `anndataR::read_h5ad` as `InMemoryAnnData` (and as `SingleCellExperiment` or `Seurat` when installed) equals `tests/fixtures/mock_expected.json`; Python is not initialised afterwards |
| `irkernel_starts` | IRkernel started from a hand-written connection file (five free ports, `tcp`, `hmac-sha256`) listens on its shell port and answers with a ZeroMQ greeting; stopped with SIGTERM |
| `quarto_render_r` | `tests/notebook_r.qmd` (Jupytext-stable front matter with `engine: knitr` and a `kernelspec` block; reads `notebook_r.params.yml` with `yaml`, the fixture with `anndataR`, draws a `ggplot2` figure) renders offline under the stage guardrail environment (`HOME`, `TMPDIR` and `XDG_*` in hidden folders of the render directory) to one self-contained HTML; stand-in `python`, `python3` and `jupyter` commands first on `PATH` must never be called |
| `freeze_written` | the same render in a project with `execute: freeze: true` writes `_freeze/notebook_r/execute-results/html.json` whose `hash` is the md5 of the source, and `_freeze/notebook_r/figure-html/` |

Test documents and fixtures: `tests/notebook_r.qmd`, `tests/notebook_r.params.yml`,
`tests/fixtures/` (see `tests/fixtures/README.md`). The library list to extend when a package is
added is `LIBRARIES` in `tests/checks.sh`.

Measured (final build): image 2.24 GB (2,242,053,590 bytes, `docker image inspect`);
`/opt/conda` 1.7 GB, `/opt/quarto` 420 MB.

## Rebuild procedure (adding a package)

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-r-sc-base:$(cat containers/magic-r-sc-base/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`).
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.

1. Choose each package to add, with one exact version from conda-forge or bioconda. It must not
   bring a `python` package.
2. Add each spec, pinned (`channel::package=version`), to `environment.yml`.
3. Dry-run solve and keep the output (record only; the lock below decides what is installed):
   ```bash
   docker run --rm --network host -v "$PWD/containers/magic-r-sc-base/environment.yml:/tmp/environment.yml:ro" \
     mambaorg/micromamba:2.10.0-debian13-slim micromamba create --dry-run --strict-channel-priority -n solve -f /tmp/environment.yml
   ```
4. Regenerate the lock **without re-solving the existing pins**: in a throwaway container of
   the current image, as root, install the new specs with `--freeze-installed`, then print the
   lock with the lock export command:
   ```bash
   docker run --rm --network host -u 0 --entrypoint /bin/sh "$IMG" -c \
     'micromamba install -n base -y --freeze-installed -c conda-forge -c bioconda "<channel>::<package>=<version>" >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-r-sc-base/environment.lock.txt.new
   grep -v '^[#@]' containers/magic-r-sc-base/environment.lock.txt     | sort > "$S/old.sorted"
   grep -v '^[#@]' containers/magic-r-sc-base/environment.lock.txt.new | sort > "$S/new.sorted"
   comm -23 "$S/old.sorted" "$S/new.sorted" | wc -l   # must be 0: no existing line changed or vanished
   comm -13 "$S/old.sorted" "$S/new.sorted"           # the added packages only; no /python-
   mv containers/magic-r-sc-base/environment.lock.txt.new containers/magic-r-sc-base/environment.lock.txt
   ```
   If the install fails, the first `comm` count is not 0, or a `python` package appears, stop:
   this procedure only adds packages and never moves an existing pin.
5. Add the new libraries to `LIBRARIES` in `tests/checks.sh`.
6. Rebuild without cache (host network: the default bridge has no DNS on the workstation):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-r-sc-base/`
7. Run both smoke tests; all checks must pass.
