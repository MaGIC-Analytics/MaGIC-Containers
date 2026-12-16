# Test fixtures for magic-quarto-assemble

| Folder | Used by check | Content |
|---|---|---|
| `markdown_site/` | `render_markdown_site` | A two-page `website` project of plain Markdown with `embed-resources: true`. |
| `frozen_site/` | `assemble_frozen`, `missing_freeze_fails`, `hash_matches` | A `website` project with `execute: freeze: true`: `index.qmd` (no code) and two stage documents with executable chunks, each with its committed freeze entry under `_freeze/<stage>/`. |

`frozen_site/` stages:

| Stage | Engine | Freeze entry |
|---|---|---|
| `stage_knitr.qmd` | knitr (`engine: knitr`; its `jupyter: kernelspec:` block is ignored by knitr) | `_freeze/stage_knitr/execute-results/html.json`, `_freeze/stage_knitr/figure-html/fig-knitr-1.png` |
| `stage_python.qmd` | Jupyter, kernel `magic-py-gpu-base` | `_freeze/stage_python/execute-results/html.json`, `_freeze/stage_python/figure-html/fig-python-output-1.png` |

Each stage prints a marker that its source only computes (`MaGIC_frozen_knitr_42`,
`MaGIC_frozen_python_42`), so the marker in an assembled page can only come from the frozen
result. The `hash` in each `html.json` is the md5 of the stage's `.qmd`; check `hash_matches`
fails as soon as a stage source is edited without regenerating its freeze entry.

## Regenerating the freeze entries

Needed after any edit to `stage_knitr.qmd` or `stage_python.qmd` (even whitespace: the hash
covers the whole file). Each stage is rendered alone, inside a minimal project with
`freeze: true`, which executes it and writes `_freeze/<stage>/`. Nothing of the engines used here
enters the image.

Run from `magic-containers/`, with `S` an existing, empty scratch directory (never under `/tmp`).
Containers run as the calling user, or chown their output back to it before they exit.

```bash
F=containers/magic-quarto-assemble/tests/fixtures/frozen_site
G="$S/freeze_gen"
mkdir -p "$G"
cp "$F/stage_knitr.qmd" "$F/stage_python.qmd" "$G/"
printf 'project:\n  type: default\nexecute:\n  freeze: true\n' > "$G/_quarto.yml"

# knitr stage: R, knitr and Quarto 1.11.9 from magic-r-report, offline, as the calling user.
docker run --rm --network none --user "$(id -u):$(id -g)" -v "$G:/work" -w /work \
  ghcr.io/magic-analytics/magic-r-report:1.0.0 bash -c '
    set -e
    export HOME=/work TMPDIR=/work/.tmp XDG_CACHE_HOME=/work/.cache XDG_DATA_HOME=/work/.local/share XDG_RUNTIME_DIR=/work/.run
    mkdir -p "$TMPDIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_RUNTIME_DIR"
    quarto render stage_knitr.qmd'

# Jupyter stage: a throwaway Python prefix with a kernel named magic-py-gpu-base, created inside
# a magic-r-report container (for its Quarto 1.11.9); host network for the package download.
docker run --rm --network host -u 0 -e HOST_IDS="$(id -u):$(id -g)" -v "$G:/work" -w /work \
  ghcr.io/magic-analytics/magic-r-report:1.0.0 bash -c '
    set -e
    trap "chown -R \"\$HOST_IDS\" /work" EXIT
    micromamba create -y -p /opt/jt -c conda-forge python=3.13 ipykernel nbclient nbformat pyyaml matplotlib-base >/dev/null
    /opt/jt/bin/python -m ipykernel install --prefix /opt/jt --name magic-py-gpu-base --display-name "MaGIC Python GPU (magic-py-gpu-base)"
    export PATH="/opt/jt/bin:$PATH" QUARTO_PYTHON=/opt/jt/bin/python
    export HOME=/work TMPDIR=/work/.tmp XDG_CACHE_HOME=/work/.cache XDG_DATA_HOME=/work/.local/share XDG_RUNTIME_DIR=/work/.run
    mkdir -p "$TMPDIR" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_RUNTIME_DIR"
    quarto render stage_python.qmd'

# Replace the committed freeze entries with the new ones (nothing else from $G is kept).
rm -rf "$F/_freeze/stage_knitr" "$F/_freeze/stage_python"
mkdir -p "$F/_freeze"
cp -r "$G/_freeze/stage_knitr" "$G/_freeze/stage_python" "$F/_freeze/"

# The hashes must equal the md5 of the sources (the same test as check hash_matches).
for s in stage_knitr stage_python; do
  docker run --rm --network none -v "$PWD/$F:/fx:ro" ghcr.io/magic-analytics/magic-quarto-assemble:1.0.0 \
    bash -c "jq -r .hash /fx/_freeze/$s/execute-results/html.json; md5sum < /fx/$s.qmd"
done
```

Then run `tests/smoke.sh`. The figures are kept tiny (2 x 1.5 inches at 48 dpi, about 2.4 kB
each). The throwaway Python prefix is not pinned: `html.json` records no package version, and
the PNG bytes may differ with another `matplotlib` or R build, which no check depends on.
