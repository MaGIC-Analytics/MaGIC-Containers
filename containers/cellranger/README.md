# cellranger

10x Genomics Cell Ranger 11.0.0 with `procps-ng`. Image: `ghcr.io/magic-analytics/cellranger:11.0.0-1`
(tag = `VERSION`: the Cell Ranger version followed by the image revision). Cell Ranger brings
its own Python, STAR, samtools and libraries; the image adds only `ps` (Nextflow needs it) and
switches off usage data.

## Local build only

Cell Ranger may not be redistributed. CI never builds this image
(`.github/workflows/build.yml` skips the folder in every event and refuses a manual run that
names it), and the image is never pushed to any registry, public or private. It is built on a
machine that holds the release archive, converted to an Apptainer image file, and that file is
staged by an operator in the site's Apptainer image library, the folder that the private site
configuration names as `apptainer.libraryDir`. The release archive is never committed:
`.gitignore` refuses `*.tar.*`, `*.tgz`, `*.zip` and `*.sif` everywhere in the repository.

## Build

1. Download `cellranger-11.0.0.tar.gz` from 10x Genomics (accepting its licence terms) and put
   it alone in a new, empty folder outside the repository, `<vendor dir>`. The build reads
   that folder as a named build context, so nothing else may be in it.
2. From this folder (host network: the conda packages of the lock are downloaded; the default
   bridge has no DNS on the workstation):

   ```bash
   docker buildx build --builder default --network host \
     --build-context vendor=<vendor dir> \
     -t ghcr.io/magic-analytics/cellranger:$(cat VERSION) --load .
   ```

The build stage `unpack` bind-mounts the archive (`RUN --mount=type=bind,from=vendor,...`),
checks its sha256 against the value in the Dockerfile
(`94fc39930c11cd77a93d83a3f79865ef1290c8eeb623a715394b8ef1f060951a`, 1,125,017,472 bytes) and
unpacks it without network (`RUN --network=none`), with `--no-same-owner`; the tree is then
given to root and made world-readable and not world-writable (`chmod -R a+rX,go-w`: the archive
stores its files world-writable). The final image copies only the unpacked tree from that
stage, so neither the archive nor a copy of it is in any layer: `docker history` shows one
3.18 GB layer `COPY /opt/cellranger-11.0.0`, and the check `no_vendor_archive` finds no file of
the archive's name or size in the image.

## Apptainer image file

```bash
apptainer build <image library>/ghcr.io-magic-analytics-cellranger-11.0.0-1.img \
  docker-daemon:ghcr.io/magic-analytics/cellranger:11.0.0-1
```

`<image library>` is the site's Apptainer image library (`apptainer.libraryDir` of the private
site configuration). The file is in SIF format; its name is the one Nextflow looks up there for
the container `ghcr.io/magic-analytics/cellranger:11.0.0-1` (`/` and `:` replaced by `-`, then
`.img`), so a pipeline that names that container runs from the file and never tries to pull
it. Measured: 1.18 GB, converted in 25 s.

## Usage data

Cell Ranger collects usage data and sends it to 10x Genomics by default. The image sets

- `TENX_DISABLE_TELEMETRY=1`: collection off (any non-empty value disables it;
  `cellranger telemetry check` prints `Telemetry collection is disabled.`);
- `TENX_DISABLE_TELEMETRY_UPLOAD=1` and `TENX_DISABLE_TELEMETRY_UPDATE=1`: the upload and the
  download of the telemetry configuration are off on their own as well.

The image `ENV` holds under Apptainer with `--cleanenv` as well as under Docker. The check
`testrun` proves the switch on a full run: no telemetry banner, nothing written under `HOME`,
and the run's `_log` records `[environ] TENX_DISABLE_TELEMETRY=1`. Both smoke tests run the
container without network. Callers also write `skip-cell-annotation,true` in every `count`
configuration: its cell-annotation stage is on by default and calls the 10x cloud.

## Environment contract

- `PATH=/opt/cellranger-11.0.0/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `cellranger`, `bash` and `ps` resolve without `conda activate` and without the entrypoint.
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`, `OMP_NUM_THREADS=1`,
  `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`, and the three `TENX_DISABLE_TELEMETRY*`
  variables above. Cell Ranger's job manager sets the thread variables of each of its stages
  from the cores it reserves (`--localcores`), so the values here do not limit it.
- Default user `mambauser` (uid 57439); runs under any uid. Everything under `/opt` is owned by
  root, world-readable and not world-writable. Works on a read-only image, under Docker with
  `--read-only` and under Apptainer with `--cleanenv --no-home`.
- CPU: Cell Ranger requires SSE4.2, POPCNT and AVX2 (its preflight refuses a CPU without them,
  and warns that AVX-512 will be required by a future release).
- The base image provides every system library Cell Ranger links against; the libraries it
  brings are in its own tree.

## Packages

| Source | What | Version |
|---|---|---|
| 10x Genomics release archive | Cell Ranger, in `/opt/cellranger-11.0.0` (with its bundled STAR, samtools, Python and Martian) | 11.0.0 |
| conda-forge (`environment.yml`, `environment.lock.txt`) | `procps-ng` (`ps`) and its dependencies `libgcc`, `libgomp`, `_openmp_mutex`, `ncurses` | 4.0.6 `h3cf9a74_1` |

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`.
The licence terms of Cell Ranger are those of 10x Genomics (`/opt/cellranger-11.0.0/LICENSE`,
the release's own file, names them; `THIRD-PARTY-LICENSES.cellranger.txt` beside it covers the
bundled third-party code); the image's `org.opencontainers.image.licenses` label is `NOASSERTION` so that it
does not inherit the base image's `Apache-2.0`.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

`tests/checks.sh` (check `lock_matches_image`) runs this same line. Comparisons drop lines
starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/cellranger/tests/smoke.sh           [IMAGE_REF]   # Docker
bash containers/cellranger/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer
```

Both run locally after every build (CI never builds this image). `IMAGE_REF` defaults to
`ghcr.io/magic-analytics/cellranger:$(cat VERSION)`. Both run `tests/checks.sh` inside the image
without network (Docker: `--network none`, read-only root file system, the caller's uid;
Apptainer: `--cleanenv --no-home --net --network none`, read-only image) and print one
`PASS`/`FAIL` line per check. `MAGIC_SKIP_TESTRUN=1` skips the test run.

| Check | What it proves |
|---|---|
| `path_without_activation` | `cellranger` (from `/opt/cellranger-11.0.0/bin`), `bash` and `ps` resolve; `ps` works |
| `read_only_non_root` | non-root, nothing writable under `/opt`, everything world-readable (root-owned under Docker) |
| `lock_matches_image` | the installed conda packages equal `environment.lock.txt` |
| `version` | `cellranger --version` prints `cellranger 11.0.0` |
| `telemetry_disabled` | the three variables are `1`; `cellranger telemetry check` prints `Telemetry collection is disabled.` and writes nothing under `HOME` |
| `command_help` | `count`, `buildref gex`, `buildref vdj`, `buildref gtf` and `telemetry` print their help; `multi` reports that it is obsolete |
| `cpu_flags` | the CPU has SSE4.2, POPCNT and AVX2 |
| `no_vendor_archive` | no file named `cellranger-*.tar*` and no file of the archive's size in the image |
| `licence_present` | the release's own `/opt/cellranger-11.0.0/LICENSE` is readable, has the sha256 of the file in the release and names the licence terms; `THIRD-PARTY-LICENSES.cellranger.txt` is present |
| `testrun` | `cellranger testrun` (the release's own tiny data set, 2 cores, 8 GB) exits 0 and writes the raw and filtered matrices, `qc_report.html`, the per-sample `web_summary.html`, `metrics_summary.csv` and BAM; no telemetry banner, nothing under `HOME`, `_log` records `TENX_DISABLE_TELEMETRY=1` |

Measured (this build): image 3.29 GB (`docker image ls`; `/opt/cellranger-11.0.0` 3.1 GB,
`/opt/conda` 20 MB); Docker smoke test 85 s, most of it the test run.

## Rebuild procedure (a new Cell Ranger release)

1. Put the new archive alone in a new `<vendor dir>`; record its sha256 and size.
2. In the Dockerfile, change `CELLRANGER_VERSION`, `CELLRANGER_SHA256`, the archive name of the
   bind mount, the `COPY` path, `PATH` and the `org.opencontainers.image.version` label; in
   `tests/checks.sh`, `CR_HOME`, `CR_VERSION_EXPECT` and `CR_ARCHIVE_BYTES`; set `VERSION` to
   `<release>-1`.
3. Run `ldd` over the new tree inside the base image and confirm that no shared library is
   missing that the tree does not bring itself.
4. Build, run both smoke tests, convert to the image library under the new name.
