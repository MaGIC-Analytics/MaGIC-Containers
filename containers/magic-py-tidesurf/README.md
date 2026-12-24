# magic-py-tidesurf

tidesurf 0.4.0 (spliced, unspliced and ambiguous molecule counts per cell and gene from 10x
Genomics BAM files, for RNA velocity) with pysam 0.24.1, on Python 3.13. A tool image for pipeline
steps: no Jupyter kernel, no Quarto. Image: `ghcr.io/magic-analytics/magic-py-tidesurf:1.0.0`
(tag = `VERSION`). The image holds software only.

## Packages

Direct dependencies (`environment.yml`), with the exact builds installed from
`environment.lock.txt` (94 conda packages, every one pinned by URL and md5; conda-forge and
bioconda):

| conda package | version and build | why |
|---|---|---|
| `python` | 3.13.18 `hf47f18c_101_cp313` | |
| `pysam` | 0.24.1 `py313h4b224ce_0` (bioconda) | BAM access (bundles htslib) |
| `numpy` | 2.5.5 `py313hb5f73ae_1` | declared dependency of tidesurf |
| `scipy` | 1.18.1 `py313hb5f73ae_5` | declared dependency of tidesurf |
| `anndata` | 0.14.0 `pyh742d864_0` | declared dependency of tidesurf; writes the `.h5ad` output |
| `polars` | 2.2.0 `pyh3138b34_2` (with `polars-runtime-32` 2.2.0) | declared dependency of tidesurf |
| `tqdm` | 4.70.2 `pyhfa0c392_0` | declared dependency of tidesurf |
| `cython` | 3.3.2 `py313hb646302_0` | declared (run-time) dependency of tidesurf |
| `procps-ng` | 4.0.8 `h1e8adbd_0` | `ps`, needed by Nextflow's task wrapper |

### The PyPI package

tidesurf exists only on PyPI. It comes from `requirements.pip.lock.txt`:

| PyPI distribution | file | sha256 |
|---|---|---|
| `tidesurf` 0.4.0 | `tidesurf-0.4.0-cp313-cp313-manylinux_2_17_x86_64.manylinux2014_x86_64.whl` (2,479,428 bytes) | `d3e2fe00a3c1b1947584c3d00c849aae63ec08c5b9154a8b5cbb9658af289d43` |

The Dockerfile installs it in its own layer after the conda layer with
`pip install --no-deps --require-hashes --only-binary=:all:`, so every dependency comes from the
conda lock, only the hash-pinned wheel can be installed, and nothing is built from source. The
build then runs `pip check` and fails if any declared dependency is missing or of the wrong
version. The smoke test runs `pip check` again and loads every entry point of the pip-installed
distribution.

### Licence of tidesurf

tidesurf is free software under the **GNU General Public License, version 3 only**
(`License-Expression: GPL-3.0-only` in its metadata). This image redistributes it unmodified:

- upstream repository: <https://github.com/janschleicher/tidesurf> (source of the release);
- pinned release: tidesurf **0.4.0** from PyPI, wheel
  `tidesurf-0.4.0-cp313-cp313-manylinux_2_17_x86_64.manylinux2014_x86_64.whl`, sha256
  `d3e2fe00a3c1b1947584c3d00c849aae63ec08c5b9154a8b5cbb9658af289d43`;
- the full licence text is in the image twice, unchanged: as the wheel ships it,
  `/opt/conda/lib/python3.13/site-packages/tidesurf-0.4.0.dist-info/licenses/LICENSE`, and as a
  copy, `/opt/magic/LICENSES/tidesurf-0.4.0.GPL-3.0.txt` (35,149 bytes, sha256
  `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`, the text the Free Software
  Foundation publishes). Check `licence_text` asserts both.

The other packages keep their own licences, as their conda packages install them under
`/opt/conda`.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest).

## Use

```bash
tidesurf --orientation sense --no_filter_cells -o <out_dir> \
    --bam_path <sample>.bam -- <sample_dir> <genes.gtf>
```

`--orientation sense` for 10x 3' libraries and `antisense` for 5'. tidesurf reads the GTF
attributes `gene_id`, `gene_name`, `gene_type`, `transcript_id`, `transcript_name`,
`transcript_type`, `exon_number` and `exon_id`, as GENCODE and Cell Ranger references carry
them, and writes one `.h5ad` per BAM with layers `spliced`, `unspliced` and `ambiguous`.

## Environment contract

- `PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `python`, `tidesurf`, `bash`, `ps` and `micromamba` resolve without `conda activate`.
- `CONDA_PREFIX=/opt/conda`; `CONDA_DEFAULT_ENV` is not set.
- `PYTHONNOUSERSITE=1`: `~/.local/lib/python3.13/site-packages` is never on `sys.path`.
- `OMP_NUM_THREADS=1`, `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`.
- `ENTRYPOINT` is empty; `CMD ["/bin/bash"]`.
- Default user `mambauser`; runs under any uid. Everything under `/opt`, the PyPI files
  included, is owned by root, world-readable and not world-writable. Works on a read-only image,
  under Docker with `--read-only` and under Apptainer with `--cleanenv --no-home`.
- No package cache and no downloaded archive in any layer (both lock files are bind-mounted into
  the build, not copied).
- The image sets no cache variable, and a caller needs to export none: neither numba nor
  Matplotlib is installed, and tidesurf runs with a read-only home (shown by the smoke tests).

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

`tests/checks.sh` (check `lock_matches_image`) runs this same line; it lists the conda packages
only. Comparisons drop lines starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-py-tidesurf/tests/smoke.sh            [IMAGE_REF]  # Docker; CI runs this one only
bash containers/magic-py-tidesurf/tests/smoke_apptainer.sh  [IMAGE_REF]  # host Apptainer
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-py-tidesurf:$(cat VERSION)`. Both scripts
run `tests/checks.sh` inside the image with no network (`--network none`; Apptainer
`--net --network none`), a read-only root file system, the caller's uid, a read-only home and a
fresh scratch directory, and print one `PASS`/`FAIL` line per check:

| Check | What it proves |
|---|---|
| `path_without_activation` | `python`, `tidesurf`, `bash`, `ps`, `micromamba` resolve; `CONDA_PREFIX` is `/opt/conda`; Python 3.13 imports tidesurf and pysam from an empty environment; `tidesurf --version` is 0.4.0 |
| `libraries_load` | every module in `LIBRARIES` imports; prints the versions |
| `read_only_non_root` | non-root, `/opt` not writable, root-owned (Docker) and world-readable |
| `lock_matches_image` | the installed conda package set equals `environment.lock.txt` |
| `pip_lock_matches_image` | the distributions pip installed are exactly the pins of `requirements.pip.lock.txt` |
| `pip_check` | `pip check` finds no broken requirement |
| `pip_entry_points` | every entry point of the pip-installed distributions loads (`tidesurf = tidesurf.main:main`) |
| `thread_caps` | the three thread variables are 1 |
| `user_site_blocked` | a module planted under `$HOME/.local/lib/python3.13/site-packages` is not importable (and is, as a control, without `PYTHONNOUSERSITE`) |
| `licence_text` | the full GPL-3.0 text of tidesurf is in its dist-info and in `/opt/magic/LICENSES/`, unchanged (size, sha256, first line, last section, the wheel's `RECORD` hash) |
| `tidesurf_synthetic_bam` | tidesurf on a synthetic BAM and GTF (`tests/synthetic_bam.py`: three cells, one two-exon gene, seed 42) counts exactly the simulated molecules: per cell 6 spliced, 3 unspliced, 0 ambiguous |

## Measured

Build of 1.0.0 on an x86_64 workstation (`docker build --network=host`, default `docker`
build driver): 14 s; image 849 MB (`docker image inspect`: 849,150,967 bytes; the conda layer
740 MB, the PyPI layer 11 MB); Apptainer image converted from it 292 MB.

## Rebuild procedure

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-py-tidesurf:$(cat containers/magic-py-tidesurf/VERSION)`.
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.

1. Change the pins in `environment.yml` (one exact version each, from conda-forge or bioconda).
   A new tidesurf version may declare other dependencies: read its PyPI metadata and pin each in
   `environment.yml`.
2. Solve in a throwaway container with a scratch prefix mounted at `/opt/conda` (the prefix is
   not relocatable, so it is solved at its final path) and export the lock;
   `CONDA_OVERRIDE_ARCHSPEC=x86_64` keeps the solve independent of the solving machine's CPU:
   ```bash
   docker run --rm --network host -u "$(id -u):$(id -g)" \
     -e HOME=/work/home -e CONDA_OVERRIDE_ARCHSPEC=x86_64 \
     -e MAMBA_ROOT_PREFIX=/work/root -e CONDA_PKGS_DIRS=/work/pkgs \
     -v "$S:/work" -v "$S/prefix:/opt/conda" \
     -v "$PWD/containers/magic-py-tidesurf/environment.yml:/env/environment.yml:ro" \
     --entrypoint /bin/bash mambaorg/micromamba:2.10.0-debian13-slim -c \
     'micromamba create -y -p /opt/conda --strict-channel-priority -f /env/environment.yml >/dev/null 2>&1 && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-py-tidesurf/environment.lock.txt
   ```
   `S` is an existing scratch directory under the workspace (never `/tmp`) holding an empty
   `prefix/` and a `home/`.
3. For a new tidesurf version, write `requirements.pip.lock.txt` from the PyPI JSON of that
   release (`https://pypi.org/pypi/tidesurf/<version>/json`): one line
   `tidesurf==<version> --hash=sha256:<sha256 of the cp313 manylinux x86_64 wheel>`.
4. Rebuild without cache (host network):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-py-tidesurf/`
5. Run the Docker and the Apptainer smoke test; all checks must pass.
