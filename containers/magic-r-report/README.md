# magic-r-report

Standalone Quarto 1.11.9 with R 4.5 (knitr, rmarkdown, DT, plotly) for the magic module
`QUARTO_REPORT`. Image: `ghcr.io/magic-analytics/magic-r-report:1.0.0` (tag = `VERSION`). The
image holds software only; the report template lives in `magic-modules`
(`modules/magic/quarto/report/assets/`).

## Quarto route: the standalone release

Quarto is the standalone release
`https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-amd64.tar.gz`
(138,715,961 bytes, sha256 `9d037baa3b38ffac7217edca1d2e53760b0fab4d5749220740a32056e03a1530`,
checked by `ADD --checksum`), unpacked in a separate build stage into `/opt/quarto` (the
tarball has one top-level directory, `quarto-1.11.9/`, which is stripped). It carries its own
deno, deno_dom, pandoc, dart-sass, esbuild, typst and typst-gather under
`/opt/quarto/bin/tools/x86_64/` and finds them from its own location, so **no `QUARTO_*`
variable is set and nothing depends on conda activation**. The conda `quarto` package is not
installed (the conda fallback was not needed). Proven under Docker without network and under
`apptainer exec --cleanenv --no-home` with the module's render environment (`HOME`, `TMPDIR` and
the `XDG_*` directories inside the task directory; check `render_self_contained`).
`quarto --version` prints `1.11.9`, also from an empty environment.
Quarto runs R through `Rscript` on `PATH`. (`pandoc` 3.14 from conda-forge is also installed, as
a dependency of `r-rmarkdown`; Quarto uses its own bundled pandoc.)

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (165 packages in total, every one pinned by URL and md5):

| conda package | version and build | channel | R library |
|---|---|---|---|
| `r-base` | 4.5.3 `hd9d65d3_7` | conda-forge | R 4.5.3 |
| `r-knitr` | 1.52 `r45hacb3a79_0` | conda-forge | knitr |
| `r-rmarkdown` | 2.32 `r45hacb3a79_0` | conda-forge | rmarkdown |
| `r-dt` | 0.34.0 `r45hc72bb7e_1` | conda-forge | DT |
| `r-plotly` | 4.12.1 `r45hc72bb7e_0` | conda-forge | plotly |
| `r-htmltools` | 0.5.9 `r45h3697838_0` | conda-forge | htmltools |
| `r-jsonlite` | 2.0.0 `r45hddc5280_2` | conda-forge | jsonlite |
| `r-data.table` | 1.18.6.1 `r45hbd9402d_0` | conda-forge | data.table |
| `r-ggplot2` | 4.0.5 `r45h9cad52b_0` | conda-forge | ggplot2 |
| `r-base64enc` | 0.1_6 `r45h54b55ab_0` | conda-forge | base64enc |
| `procps-ng` | 4.0.6 `h3cf9a74_1` | conda-forge | (`ps`, needed by Nextflow's task wrapper) |

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest; linux/amd64 manifest `sha256:fd932cb5baacb572f3c41e9230c5b0cef4a7b26c211f1e247197adda3898fd00`).

## Environment contract

- `PATH=/opt/quarto/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `quarto`, `R`, `Rscript`, `bash` and `ps` resolve without `conda activate` and without the
  entrypoint. No `QUARTO_*` variable is set (none is needed, see below).
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
- `R_LIBS_USER`, `R_PROFILE_USER`, `R_ENVIRON_USER` point under `/opt/magic/nonexistent/`, which
  does not exist, so a home-directory R library, `.Rprofile` or `.Renviron` never leaks in.
- Default user `mambauser` (uid 57439); runs under any uid. Everything under `/opt` is owned by
  root, world-readable and not world-writable. Works on a read-only image with `--cleanenv` and
  `--no-home` under Apptainer.
- No package cache, no downloaded archive in any layer (`micromamba clean -afy` in the install
  layer; the lock file is bind-mounted into the build, not copied).
- `MAMBA_ROOT_PREFIX=/opt/conda` and the other `MAMBA_*` variables come from the base image.

### Conda activation scripts and the decision taken

`/opt/conda/etc/conda/activate.d/` holds, after the install:

| Script | Sets | Needed at run time? |
|---|---|---|
| `activate-binutils_linux-64.sh`, `activate-gcc_linux-64.sh`, `activate-gxx_linux-64.sh` | compiler variables (`CC`, `CXX`, `CFLAGS`, `LD`, …) | No: nothing is compiled at run time. Not baked in. |
| `activate-r-base.sh` | runs `R CMD javareconf`; sets `RSTUDIO_WHICH_R` | No: no Java, no RStudio. Not baked in. |
| `libglib_activate.sh` | prepends `$CONDA_PREFIX/share` to `XDG_DATA_DIRS` | No: GLib/GTK data lookup only; R graphics (ragg, pdf, Cairo png) need it not. Not baked in. |

## What survives the render (for the report template)

`tests/smoke.qmd` is rendered exactly as the module will render (the module's environment exports,
`cp -L` to `report.qmd`, a minimal `_quarto.yml`, a `params.yml` with `title`, `subtitle`,
`bundles_dir`, and `quarto render report.qmd --execute-params params.yml -M embed-resources:true`).
The document sets no `embed-resources` key: the command-line flag alone gives one
self-contained HTML (plot as `data:image/png;base64`, DT and plotly widgets inlined, no
`report_files/`, no remote script or stylesheet), with no network.

Result (Docker and Apptainer, 2026-12-08):

| How the attribute was written | Survives? | Where it lands in the HTML |
|---|---|---|
| On the callout itself: `::: {.callout-warning data-magic-warning="code"}` | **yes** | on the callout's outer element: `<div class="callout callout-style-default callout-warning callout-titled" data-magic-warning="code">` |
| On a plain wrapping div: `:::: {data-magic-warning="code"}` around `::: {.callout-warning}` | **yes** | `<div data-magic-warning="code">` whose first child is the callout `<div class="callout ... callout-warning ...">` |
| Pandoc fenced div: `::: {data-magic-module="m" data-magic-status="ok"}` | yes | `<div data-magic-module="m" data-magic-status="ok">` |
| Fenced div around a figure chunk: `::: {data-magic-artifact="id"}` | yes | `<div data-magic-artifact="id">` around the figure |
| ``htmltools::div(`data-magic-probe` = "x", ...)`` in a chunk | yes | as written |
| Raw HTML block (```` ```{=html} ````) | yes | as written |

Order is preserved: both `data-magic-warning` elements come before the `data-magic-module`
element, as written in the document. Inline R in the YAML title
(``title: "`r params$title`"``) takes the value from `params.yml`. A chunk that calls `stop()`
makes `quarto render` exit non-zero (check `render_failure_propagates`).

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

It runs under `/bin/sh`, offline, as a non-root uid, prints the lock to standard output and
contains no single quote. `tests/checks.sh` (check `lock_matches_image`) runs this same line.
Comparisons drop lines starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-r-report/tests/smoke.sh           [IMAGE_REF]   # Docker; CI runs this one only
bash containers/magic-r-report/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer; local only
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-r-report:$(cat VERSION)`. Both run
`tests/checks.sh` inside the image (same isolation as described for magic-r-de) and print one
`PASS`/`FAIL` line per check: `path_without_activation`, `libraries_load`, `read_only_non_root`,
`lock_matches_image`, `quarto_version`, `render_self_contained` (prints which
`data-magic-warning` form survived), `quarto_route`, `render_failure_propagates`. Test documents:
`tests/smoke.qmd`, `tests/smoke_fail.qmd`. The library list to extend when a package is
added is `LIBRARIES` in `tests/checks.sh`.

Measured (final build, 2026-12-08): image 2.24 GB (`docker image ls`).

## Rebuild procedure (adding a package)

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-r-report:$(cat containers/magic-r-report/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`).
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.

1. Choose each package to add, with one exact version from conda-forge or bioconda.
2. Add each spec, pinned (`channel::package=version`), to `environment.yml`.
3. Dry-run solve and keep the output (record only; the lock below decides what is installed):
   ```bash
   docker run --rm --network host -v "$PWD/containers/magic-r-report/environment.yml:/tmp/environment.yml:ro" \
     mambaorg/micromamba:2.10.0-debian13-slim micromamba create --dry-run -n solve -f /tmp/environment.yml
   ```
4. Regenerate the lock **without re-solving the existing pins** (the add-a-package procedure):
   in a throwaway container of the current image, as root, install the new specs with
   `--freeze-installed`, then print the lock with the lock export command:
   ```bash
   docker run --rm --network host -u 0 --entrypoint /bin/sh "$IMG" -c \
     'micromamba install -n base -y --freeze-installed -c conda-forge -c bioconda "<channel>::<package>=<version>" >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-r-report/environment.lock.txt.new
   grep -v '^[#@]' containers/magic-r-report/environment.lock.txt     | sort > "$S/old.sorted"
   grep -v '^[#@]' containers/magic-r-report/environment.lock.txt.new | sort > "$S/new.sorted"
   comm -23 "$S/old.sorted" "$S/new.sorted" | wc -l   # must be 0: no existing line changed or vanished
   comm -13 "$S/old.sorted" "$S/new.sorted"           # the added packages only
   mv containers/magic-r-report/environment.lock.txt.new containers/magic-r-report/environment.lock.txt
   ```
   If the install fails, or the first `comm` count is not 0, a new package needs an existing
   pin to move: stop. This procedure only adds packages; it never moves an existing pin.
   (Tried on 2026-12-08 on `magic-r-report` with `conda-forge::r-praise=1.0.0`: 0 lines
   changed, one line added.)
5. Add the new libraries to `LIBRARIES` in `tests/checks.sh`.
6. Rebuild without cache (host network: the default bridge has no DNS on the workstation):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-r-report/`
7. Run both smoke tests; all checks must pass. Then re-run the nf-test suite of the
   `QUARTO_REPORT` module in `magic-modules`.
