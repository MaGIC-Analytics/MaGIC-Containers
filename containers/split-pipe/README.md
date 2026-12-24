# split-pipe

The Parse Biosciences pipeline split-pipe 1.9.0, with STAR, samtools, htslib (`bgzip`), `pigz`
and `procps-ng`. Image: `ghcr.io/magic-analytics/split-pipe:1.9.0-1` (tag = `VERSION`: the
split-pipe version followed by the image revision).

## Local build only

split-pipe may not be redistributed. CI never builds this image
(`.github/workflows/build.yml` skips the folder in every event and refuses a manual run that
names it), and the image is never pushed to any registry, public or private. It is built on a
machine that holds the release archive, converted to an Apptainer image file, and that file is
staged by an operator in the site's Apptainer image library, the folder that the private site
configuration names as `apptainer.libraryDir`. The release archive is never committed:
`.gitignore` refuses `*.tar.*`, `*.tgz`, `*.zip` and `*.sif` everywhere in the repository.

## Build

1. Download `ParseBiosciences-Pipeline.1.9.0.zip` from Parse Biosciences (accepting its licence
   terms) and put it alone in a new, empty folder outside the repository, `<vendor dir>`. The
   build reads that folder as a named build context, so nothing else may be in it.
2. From this folder (host network: the conda packages of both locks are downloaded; the default
   bridge has no DNS on the workstation):

   ```bash
   docker buildx build --builder default --network host \
     --build-context vendor=<vendor dir> \
     -t ghcr.io/magic-analytics/split-pipe:$(cat VERSION) --load .
   ```

How the archive is used, stage by stage:

- **Stage `build`.** Installs `environment.build.lock.txt` (Python and numpy, the exact builds
  of the run-time lock, Cython, setuptools, wheel, pip and a C compiler); this is the only
  step of the stage with network, and the archive is not mounted in it. The next step runs
  without network (`RUN --network=none`): it bind-mounts the archive, checks its sha256 against
  the value in the Dockerfile
  (`3315f6fda8216d8ba9d2c7615c94adea5350a7bd8925ba5912709ebadb91ed8b`, 10,818,957 bytes),
  unpacks it with Python's `zipfile` and builds a wheel with
  `pip wheel . --no-deps --no-build-isolation --no-index`: the three Cython extensions are
  compiled, nothing is downloaded and no dependency is installed.
- **Final image.** Installs `environment.lock.txt` (the only input of the conda install; no
  solver step), then, without network, installs the wheel from the build stage through a bind
  mount with `pip install --no-deps --no-index`. The wheel, the archive and the rest of the
  unpacked release (its install scripts) are in no layer: `docker history` shows an 83 MB
  layer of the installed package after the 1.49 GB conda layer, and the check
  `no_vendor_archive` finds no file of the archive's name or size and no wheel.
- **Licence.** The build stage also sets aside the release's licence agreement,
  `Parse_Biosciences_Software_License_Agreement_v1.4.pdf`, and the final image copies it,
  unchanged and world-readable, to `/opt/split-pipe/LICENSE/` (check `licence_present`
  compares its sha256 with the file in the release).

The release's own installer is not used: `install_dependencies_conda.sh` resolves unpinned
versions at install time. The lock was solved once, in a container with no release file
mounted, from the packages that installer and `setup.py` name (see `environment.yml`).

## Apptainer image file

```bash
apptainer build <image library>/ghcr.io-magic-analytics-split-pipe-1.9.0-1.img \
  docker-daemon:ghcr.io/magic-analytics/split-pipe:1.9.0-1
```

`<image library>` is the site's Apptainer image library (`apptainer.libraryDir` of the private
site configuration). The file is in SIF format; its name is the one Nextflow looks up there for
the container `ghcr.io/magic-analytics/split-pipe:1.9.0-1` (`/` and `:` replaced by `-`, then
`.img`), so a pipeline that names that container runs from the file and never tries to pull
it. Measured: 520 MB, converted in 16 s.

## Calling split-pipe

What every caller (a pipeline module) passes or sets, each shown by the smoke test:

- **`--start_timeout 0`.** At start split-pipe runs `conda list` to record its environment; the
  image has no `conda` command, and without this option the run stops with
  `Problem: Subprocess failed: conda list` (check `needs_start_timeout`).
- **`--nthreads <cores>`.** Without it split-pipe uses the CPU count of the host, not the cores
  reserved for the task.
- **`NUMBA_CACHE_DIR` and `MPLCONFIGDIR`, each a writable directory** (for example inside the
  task directory). scanpy compiles numba functions with caching at import; with the image's
  read-only file system and no writable cache directory, `import scanpy` (and so every mode
  but `-V`, `--help` and `--explain`) fails with `cannot cache function ...: no locator
  available`. Matplotlib only warns and falls back to a temporary directory.
- **`USER` (or `LOGNAME`).** split-pipe writes `Run on <host> (<machine> <system>) by <user>`
  into its log and summaries and takes the user from Python's `getpass`, which reads these
  variables first and the account database otherwise. Under Docker with `--user <uid>` the
  uid has no account in the image and, with neither variable set, the run stops with
  `KeyError: 'getpwuid(): uid not found'`. Under Apptainer the account exists. Whatever value
  is set is what the outputs record. split-pipe also writes the host name into its log and
  summaries and has no switch for it, so callers must not publish those files unfiltered.

split-pipe sends no usage data: it has no network code. Its HTML reports load JavaScript and
fonts from public CDNs when they are opened in a browser.

## Environment contract

- `PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `split-pipe`, `python`, `STAR`, `samtools`, `bgzip`, `pigz`, `gzip` and `ps` resolve without
  `conda activate`; `split-pipe` runs `/opt/conda/bin/python`.
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`, `OMP_NUM_THREADS=1`,
  `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`, `PYTHONNOUSERSITE=1` (a bind-mounted home
  directory never shadows or extends the pinned environment).
- Default user `mambauser` (uid 57439); runs under any uid with the variables above. Everything
  under `/opt` is owned by root, world-readable and not world-writable; Python byte code is
  compiled at build time. Works on a read-only image, under Docker with `--read-only` and
  under Apptainer with `--cleanenv --no-home`.
- The fontconfig cache is built into the image.

## Packages

Direct dependencies (`environment.yml`), with the exact builds in `environment.lock.txt` (236
packages, each pinned by URL and md5):

| Package | Version | Channel | Why |
|---|---|---|---|
| `python` | 3.12.16 | conda-forge | split-pipe requires Python 3.12.8 or later |
| `numpy`, `pandas`, `polars`, `pyarrow`, `scipy` | 2.2.6, 2.3.3, 2.2.0, 26.0.1, 1.18.1 | conda-forge | `setup.py` (pandas below 3.0) |
| `matplotlib-base`, `seaborn-base` | 3.11.2, 0.13.2 | conda-forge | `setup.py` and the report code (matplotlib without a GUI toolkit) |
| `scanpy`, `anndata`, `h5py` | 1.12.5, 0.13.5, 3.16.0 | conda-forge | `setup.py` |
| `leidenalg`, `python-igraph` | 0.12.0, 1.0.0 | conda-forge | `setup.py` |
| `natsort`, `typing_extensions`, `indexed_gzip`, `jinja2`, `psutil`, `python-calamine` | 8.4.0, 4.16.0, 1.10.3, 3.1.6, 7.2.2, 0.11.0 | conda-forge | `setup.py` |
| `numba` | 0.61.2 | conda-forge | capped at 0.61.2 by the release's dependency script |
| `pysam` | 0.24.1 | bioconda | `setup.py` |
| `star`, `samtools`, `htslib` | 2.7.11b, 1.24, 1.24 | bioconda | programs split-pipe calls (`STAR`, `samtools`, `bgzip`); STAR 2.7.11b needs htslib below 1.25, which holds samtools at 1.24 |
| `pigz`, `procps-ng` | 2.8, 4.0.6 | conda-forge | `pigz` is called by split-pipe; `ps` is needed by Nextflow |
| `pip` | 26.3.1 | conda-forge | installs the wheel |

split-pipe 1.9.0 itself is the only package installed by pip. `pip check` reports one line,
`splitpipe 1.9.0 requires python-igraph, which is not installed.`: the conda-forge package
`python-igraph` 1.0.0 installs the module `igraph` under its current distribution name,
`igraph`. The build and the check `pip` accept exactly that line and confirm that `igraph`
1.0.0 is installed. `fastqc` and `unzip` are optional for split-pipe and not installed; its
immune-repertoire databases (IgBLAST, IMGT) are not installed either, so `--bcr_analysis` and
`--tcr_analysis` are not available.

split-pipe installs, as its own package data, four small zip files under
`splitpipe/scripts/db/` (`human_bcr.zip`, `human_tcr.zip`, `mouse_bcr.zip`, `mouse_tcr.zip`,
98 kB together): data files of its immune-repertoire analysis, part of the installed
software. They are the only zip files of split-pipe in the image; the release archive is not
in it.

Build stage (`environment.build.yml`, `environment.build.lock.txt`): `python` 3.12.16 and
`numpy` 2.2.6 (the same builds as the run-time lock), `cython` 3.3.2, `setuptools` 84.2.1,
`wheel` 0.48.0, `pip` 26.3.1, `gcc` 16.2.0.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`.
The licence terms of split-pipe are those of Parse Biosciences (the agreement is in
`/opt/split-pipe/LICENSE/`); the image's
`org.opencontainers.image.licenses` label is `NOASSERTION` so that it does not inherit the
base image's `Apache-2.0`.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

`tests/checks.sh` (check `lock_matches_image`) runs this same line. Comparisons drop lines
starting with `#` or `@` and sort the rest. The pip-installed split-pipe is not part of it.

## Tests

```bash
bash containers/split-pipe/tests/smoke.sh           [IMAGE_REF]   # Docker
bash containers/split-pipe/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer
```

Both run locally after every build (CI never builds this image). `IMAGE_REF` defaults to
`ghcr.io/magic-analytics/split-pipe:$(cat VERSION)`. Both run `tests/checks.sh` inside the image
without network (Docker: `--network none`, read-only root file system, the caller's uid;
Apptainer: `--cleanenv --no-home --net --network none`, read-only image) and print one
`PASS`/`FAIL` line per check. `MAGIC_SKIP_TESTRUN=1` skips the synthetic run.

| Check | What it proves |
|---|---|
| `path_without_activation` | the programs above resolve; `split-pipe` runs `/opt/conda/bin/python`; `PYTHONNOUSERSITE=1`; `ps` works |
| `read_only_non_root` | non-root, nothing writable under `/opt`, everything world-readable (root-owned under Docker) |
| `lock_matches_image` | the installed conda packages equal `environment.lock.txt` |
| `pip` | `splitpipe==1.9.0` is installed; `pip check` prints only the `python-igraph` line; `igraph` 1.0.0 is installed |
| `imports` | every Python dependency and the three compiled extensions of split-pipe import |
| `versions` | `split-pipe -V` prints `split-pipe v1.9.0`; STAR 2.7.11b, samtools 1.24 |
| `listings` | `--help`, `--explain`, `--kit_list` (10 kits across 4 chemistries), `--chem_list`, `--bc_list` (13 barcode sets) |
| `no_vendor_archive` | no release archive, no wheel and no file of the archive's size in the image |
| `licence_present` | `/opt/split-pipe/LICENSE/Parse_Biosciences_Software_License_Agreement_v1.4.pdf` is a readable PDF with the sha256 of the file in the release |
| `needs_start_timeout` | a run without `--start_timeout 0` stops on `conda list` |
| `synthetic_run` | on a synthetic data set written by `tests/make_synthetic_data.py` (a 240 kb genome with 40 genes and about 480,000 read pairs from 80 cells, chemistry v3, kit `WT_mini`, seed 42): `--mode mkref`, `--mode all` for two sublibraries (samples `S1` in wells A1-A6, `S2` in A7-A12) and `--mode comb` exit 0 without network; the filtered and unfiltered matrices, the summaries, the annotated BAM and `tscp_assignment.csv.gz` are written; `count_matrix.mtx` holds cells in rows |

The synthetic genome is too small for split-pipe's default STAR index parameters (sized for
mammalian genomes); the test gives smaller ones through `--parfile`
(`mkref_star_args`). split-pipe samples at least 100,000 reads of a FASTQ to check its
content and refuses smaller input, which sets the size of the synthetic data.

Measured (this build): image 1.67 GB (`docker image ls`; `/opt/conda` 1.6 GB); Docker smoke
test 83 s, most of it the synthetic run.

## Rebuild procedure (a new split-pipe release)

1. Put the new archive alone in a new `<vendor dir>`; record its sha256 and size.
2. Read its `setup.py`, `pyproject.toml` and dependency scripts. If they name a package or a
   bound that the locks do not meet, solve both locks again in a throwaway container of the
   base image with network and **no release file mounted**, and update `environment.yml` and
   `environment.build.yml` from what was solved.
3. In the Dockerfile, change `SPLITPIPE_VERSION`, `SPLITPIPE_SHA256`, the archive name of the
   bind mount, the wheel names, the expected `pip check` line if it changes and the
   `org.opencontainers.image.version` label; in `tests/checks.sh`, `SP_VERSION_EXPECT` and
   `SP_ARCHIVE_BYTES`; set `VERSION` to `<release>-1`.
4. Build, run both smoke tests, convert to the image library under the new name.
