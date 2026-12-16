# magic-quarto-assemble

Standalone Quarto 1.11.9 with `procps-ng` and `jq`, and deliberately **no execution engine**: no
R, no Python, no Jupyter. Image: `ghcr.io/magic-analytics/magic-quarto-assemble:1.0.0`
(tag = `VERSION`). It is the image of the magic module `QUARTO_ASSEMBLE`, which assembles a
multi-page Quarto website from stage notebooks that were executed elsewhere and frozen
(`execute: freeze: true`, results under `_freeze/<stage>/`). Because nothing here can run a code
chunk, a stage whose frozen result is missing fails the render instead of being silently
recomputed. A stale result (a source edited after it was frozen) is rendered by Quarto with its
old output without any warning, so the module compares `jq -r .hash` of
`_freeze/<stage>/execute-results/html.json` with `md5sum` of `<stage>.qmd` before rendering; `jq`
and `md5sum` are in the image for that. The image holds software only.

## Quarto route: the standalone release

Quarto is the standalone release
`https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-amd64.tar.gz`
(sha256 `9d037baa3b38ffac7217edca1d2e53760b0fab4d5749220740a32056e03a1530`, checked by
`ADD --checksum`), unpacked in a separate build stage into `/opt/quarto` (the top-level
`quarto-1.11.9/` directory is stripped). It carries its own deno, pandoc, dart-sass, esbuild and
typst and finds them from its own location, so **no `QUARTO_*` variable is set and nothing
depends on conda activation**. `quarto --version` prints `1.11.9`, also from an empty
environment. The conda `quarto` package is not installed.

A frozen page renders with no engine for both engines: a knitr page (`engine: knitr`) needs no
`Rscript`, and a Jupyter page needs no `python3` when its front matter names the kernel with a
full `jupyter: kernelspec:` block (`display_name`, `language`, `name`) or has no `jupyter:` key
at all. The short form `jupyter: <kernel name>` does **not** assemble here: Quarto looks the
kernel up even though the result is frozen and stops with
`Jupyter kernel '<kernel name>' not found. Known kernels: python3.` (exit 1). Without a freeze
entry Quarto tries to execute and stops: `Failed to spawn 'Rscript'` or
`Failed to spawn 'python3'` (exit 1).

## Packages

Direct dependencies (`environment.yml`), with the exact build installed from
`environment.lock.txt` (7 packages in total, every one pinned by URL and md5):

| conda package | version and build | channel | purpose |
|---|---|---|---|
| `procps-ng` | 4.0.6 `h3cf9a74_1` | conda-forge | `ps`, needed by Nextflow's task wrapper |
| `jq` | 1.8.2 `h280c20c_1` | conda-forge | reads the `hash` of a freeze entry |

The rest of the lock is their dependencies (`libgcc`, `libgomp`, `_openmp_mutex`, `ncurses`,
`oniguruma`). `md5sum`, `bash` and `base64` come from the base image's coreutils.

Base image: `mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198`
(multi-platform index digest; linux/amd64 manifest `sha256:fd932cb5baacb572f3c41e9230c5b0cef4a7b26c211f1e247197adda3898fd00`).
The base image ships no Python, no `python3` and no R; it does ship Debian's `perl`
(`/usr/bin/perl`, a dependency of the Debian base system), which Quarto does not use as an
engine.

## Environment contract

- `PATH=/opt/quarto/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`:
  `quarto`, `bash`, `ps`, `jq` and `md5sum` resolve without `conda activate` and without the
  entrypoint. No `QUARTO_*` variable is set.
- `ENTRYPOINT` is empty (Apptainer `exec` ignores entrypoints); `CMD ["/bin/bash"]`.
- `LANG=C.UTF-8`, `LC_ALL=C.UTF-8`, `TZ=Etc/UTC`, `OMP_NUM_THREADS=1`,
  `OPENBLAS_NUM_THREADS=1`, `MKL_NUM_THREADS=1`.
- Default user `mambauser` (uid 57439); runs under any uid. Everything under `/opt` is owned by
  root, world-readable and not world-writable. Works on a read-only image with `--cleanenv` and
  `--no-home` under Apptainer.
- No package cache, no downloaded archive in any layer (`micromamba clean -afy` in the install
  layer; the lock file is bind-mounted into the build, not copied).
- No conda activation script is installed (`/opt/conda/etc/conda/activate.d/` does not exist).
- `MAMBA_ROOT_PREFIX=/opt/conda` and the other `MAMBA_*` variables come from the base image.

## What an assembled site looks like

A `website` project with `format: html: embed-resources: true` renders every page as one
self-contained HTML file: figures as `data:image/png;base64,` URIs, scripts as
`data:application/javascript` URIs, stylesheets inline or as `data:text/css` URIs. The only
references left between pages are the navbar links (`./<page>.html`). Quarto still writes
`_site/site_libs/` and `_site/search.json` next to the pages, but no page references them.
Each page is about 1.5 MB (most of it the embedded Bootstrap and its icon font).

The render runs with `HOME`, `TMPDIR` and the `XDG_*` directories inside the project directory
under hidden names (`.tmp`, `.cache`, `.local/share`, `.run`), with no network.

## Lock export command

```
micromamba env export -p /opt/conda --explicit --md5
```

It runs under `/bin/sh`, offline, as a non-root uid, prints the lock to standard output and
contains no single quote. `tests/checks.sh` (check `lock_matches_image`) runs this same line.
Comparisons drop lines starting with `#` or `@` and sort the rest.

## Tests

```bash
bash containers/magic-quarto-assemble/tests/smoke.sh           [IMAGE_REF]   # Docker; CI runs this one only
bash containers/magic-quarto-assemble/tests/smoke_apptainer.sh [IMAGE_REF]   # host Apptainer; local only
```

`IMAGE_REF` defaults to `ghcr.io/magic-analytics/magic-quarto-assemble:$(cat VERSION)`. Both run
`tests/checks.sh` inside the image (Docker: no network, read-only root filesystem, the caller's
uid; Apptainer: `--cleanenv --no-home`, read-only image) and print one `PASS`/`FAIL` line per
check:

| Check | What it proves |
|---|---|
| `path_without_activation` | `quarto`, `bash`, `ps`, `jq`, `md5sum` resolve; Quarto runs by absolute path from an empty environment |
| `no_engines` | none of `R`, `Rscript`, `python`, `python3`, `jupyter` resolves on `PATH` or exists in `/opt/conda/bin` |
| `read_only_non_root` | non-root, nothing writable under `/opt`, everything world-readable (root-owned under Docker) |
| `lock_matches_image` | the installed packages equal `environment.lock.txt`; no engine and no conda `quarto` among them |
| `quarto_version` | `1.11.9`, the standalone release, no `QUARTO_*` variable |
| `render_markdown_site` | `tests/fixtures/markdown_site/` (two Markdown pages) renders offline, each page one self-contained HTML (embedded `data:text/css` stylesheets are decoded and searched for remote references too) |
| `assemble_frozen` | `tests/fixtures/frozen_site/` (a knitr stage and a Jupyter stage, both frozen) renders as a whole project: exit 0, each stage page carries its frozen figure as a data URI and a marker only the frozen result contains, nothing is executed and the freeze entries are unchanged |
| `missing_freeze_fails` | the same project with one stage's `_freeze/<stage>/` removed exits non-zero, for each stage, asking for `Rscript` or `python3` |
| `hash_matches` | for each stage of the fixture, `jq -r .hash` of its `html.json` equals `md5sum` of its `.qmd` |

`tests/fixtures/README.md` describes the fixtures and how to regenerate the freeze entries after
editing a stage document (`hash_matches` fails until that is done).

Measured (final build): image 548 MB (`docker image ls`; `/opt/quarto` 420 MB, `/opt/conda`
23 MB).

## Rebuild procedure (adding a package)

Run from `magic-containers/`, with `IMG=ghcr.io/magic-analytics/magic-quarto-assemble:$(cat containers/magic-quarto-assemble/VERSION)`
and an existing scratch directory `S` under the workspace (never `/tmp`).
A tag that has been published is never rebuilt in place: bump `VERSION` first if it was.
No package that can execute a code chunk (R, Python, Jupyter, a kernel) may be added: the image
exists to have none (check `no_engines`).

1. Choose each package to add, with one exact version from conda-forge.
2. Add each spec, pinned (`channel::package=version`), to `environment.yml`.
3. Regenerate the lock **without re-solving the existing pins**: in a throwaway container of the
   current image, as root, install the new specs with `--freeze-installed`, then print the lock
   with the lock export command:
   ```bash
   docker run --rm --network host -u 0 --entrypoint /bin/sh "$IMG" -c \
     'micromamba install -n base -y --freeze-installed -c conda-forge "<channel>::<package>=<version>" >/dev/null && micromamba env export -p /opt/conda --explicit --md5' \
     > containers/magic-quarto-assemble/environment.lock.txt.new
   grep -v '^[#@]' containers/magic-quarto-assemble/environment.lock.txt     | sort > "$S/old.sorted"
   grep -v '^[#@]' containers/magic-quarto-assemble/environment.lock.txt.new | sort > "$S/new.sorted"
   comm -23 "$S/old.sorted" "$S/new.sorted" | wc -l   # must be 0: no existing line changed or vanished
   comm -13 "$S/old.sorted" "$S/new.sorted"           # the added packages only
   mv containers/magic-quarto-assemble/environment.lock.txt.new containers/magic-quarto-assemble/environment.lock.txt
   ```
   If the install fails, or the first `comm` count is not 0, a new package needs an existing
   pin to move: stop. This procedure only adds packages; it never moves an existing pin.
4. Rebuild without cache (host network: the default bridge has no DNS on the workstation):
   `docker build --no-cache --network=host -t "$IMG" containers/magic-quarto-assemble/`
5. Run both smoke tests; all checks must pass. Then re-run the nf-test suite of the
   `QUARTO_ASSEMBLE` module in `magic-modules`.
