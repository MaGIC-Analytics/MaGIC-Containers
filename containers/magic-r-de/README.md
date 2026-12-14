# magic-r-de

R 4.5 / Bioconductor 3.22 image for the magic modules `TXIMPORT`, `DESEQ2` and `DE_PLOTS`.
Image: `ghcr.io/magic-analytics/magic-r-de:1.0.1` (tag = `VERSION`; changes at the end).
The image holds packages only; the analysis scripts live in `magic-modules` (each module's
`templates/`).

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (207 packages in total, every one pinned by URL and md5):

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

Every R package the module templates load with `library()` or call as `pkg::` is a direct entry
(checked for 1.0.1; base and recommended R packages excepted). The three Bioconductor
infrastructure packages were added in 1.0.1 at the versions already locked: the lock file did
not change.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest; linux/amd64 manifest `sha256:fd932cb5baacb572f3c41e9230c5b0cef4a7b26c211f1e247197adda3898fd00`).
Fonts come with `r-base` (`fonts-conda-ecosystem`: DejaVu Sans Mono, Inconsolata, Source Code Pro,
Ubuntu); the fontconfig cache is built into the image at build time.

## Environment contract

- `PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`: `R`,
  `Rscript`, `bash` and `ps` resolve without `conda activate` and without the entrypoint.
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
`tests/checks.sh` inside the image and print one `PASS`/`FAIL` line per check:
`path_without_activation`, `libraries_load`, `read_only_non_root`, `lock_matches_image`,
`thread_caps`, `graphics_headless`, `deseq2_micro_run`. Docker: no network, read-only root
filesystem, tmpfs `/tmp` and scratch, caller's uid:gid, entrypoint bypassed. Apptainer: one
`apptainer exec --cleanenv --no-home docker-daemon:<image>:<tag>` with `tests/`, the lock file
and a scratch directory bound explicitly; scratch and Apptainer cache under
`${MAGIC_SMOKE_SCRATCH:-<workspace>/.nfx-home/smoke_apptainer}`. The library list to extend when
a package is added is `LIBRARIES` in `tests/checks.sh` (it lives nowhere else).

Measured (`docker image ls`): 1.0.0 (2026-12-08) 1.85 GB; 1.0.1 (2026-12-11) 1.85 GB.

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
5. Add the new libraries to `LIBRARIES` in `tests/checks.sh`.
6. Rebuild without cache (host network: the default bridge has no DNS on the workstation):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-r-de/`
7. Run both smoke tests; all checks must pass. Then re-run the nf-test suites of the
   modules that use the image (`TXIMPORT`, `DESEQ2`, `DE_PLOTS` in `magic-modules`).

## Changes

- `1.0.0` (2026-12-08; on GHCR since 2026-12-11): first release.
- `1.0.1` (2026-12-11): `OMP_NUM_THREADS`, `OPENBLAS_NUM_THREADS` and `MKL_NUM_THREADS` set to `1`
  in the image `ENV`; `bioconductor-summarizedexperiment` 1.40.0, `bioconductor-s4vectors` 0.48.1
  and `bioconductor-biocparallel` 1.44.0 become direct pins of `environment.yml`. Same package set
  as 1.0.0: `environment.lock.txt` is unchanged and the package export of the image equals 1.0.0's.
