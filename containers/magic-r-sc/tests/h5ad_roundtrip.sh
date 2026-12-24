#!/usr/bin/env bash
# .h5ad round trip between Python anndata and this image, run on the host.
#
# Usage: tests/h5ad_roundtrip.sh PYTHON_IMAGE [IMAGE_REF] [docker|apptainer]
#   PYTHON_IMAGE  a local Docker image with Python, anndata, h5py, numpy, pandas and scipy
#                 (for example ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0)
#   IMAGE_REF     this image; defaults to ghcr.io/magic-analytics/<image directory name>:$(cat VERSION).
#                 With the apptainer engine it may also be a .sif file.
#   engine        how the R side runs (default docker); the Python side always runs in Docker
#
# 1. Python writes original.h5ad (tests/roundtrip/make_h5ad.py): CSR int32 counts in X, a
#    float32 layer, obs and var columns of every kind anndata writes, obsm, a flat uns.
# 2. R reads it with anndataR as a SingleCellExperiment and as a Seurat object and writes each
#    back to .h5ad (tests/roundtrip/roundtrip.R).
# 3. Python reads all three and writes the slot-by-slot table (tests/roundtrip/compare.py).
# Everything runs offline and as the calling user. Output goes to
#   ${MAGIC_SMOKE_SCRATCH:-<workspace>/.nfx-home/smoke_roundtrip}/<image>.<random>/
# (kept, and printed at the end). Exit status 0 when X and the names survive both round trips.

set -uo pipefail

here="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd -P)"
imgdir="$(dirname -- "$here")"
name="$(basename -- "$imgdir")"
version="$(tr -d '[:space:]' <"$imgdir/VERSION")"
PY_IMG="${1:?usage: h5ad_roundtrip.sh PYTHON_IMAGE [IMAGE_REF] [docker|apptainer]}"
IMG="${2:-ghcr.io/magic-analytics/${name}:${version}}"
ENGINE="${3:-docker}"
ws="$(cd -- "$imgdir/../../.." && pwd -P)"
base="${MAGIC_SMOKE_SCRATCH:-$ws/.nfx-home/smoke_roundtrip}"

docker image inspect "$PY_IMG" >/dev/null 2>&1 || { echo "FAIL h5ad_roundtrip: $PY_IMG not in the local Docker daemon" >&2; exit 1; }
mkdir -p "$base"
work="$(mktemp -d "$base/${name}.XXXXXX")"
mkdir -p "$work/home"
echo "h5ad round trip: Python $PY_IMG, R $IMG ($ENGINE), work $work"

py() { # py <script> : run a tests/roundtrip Python script in the Python image
    docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME=/work/home \
        -v "$here/roundtrip:/rt:ro" -v "$work:/work" --entrypoint /bin/bash \
        "$PY_IMG" -c "python -I /rt/$1 /work"
}

py make_h5ad.py || { echo "FAIL h5ad_roundtrip: Python could not write original.h5ad"; exit 1; }

case "$ENGINE" in
    docker)
        docker image inspect "$IMG" >/dev/null 2>&1 || { echo "FAIL h5ad_roundtrip: $IMG not in the local Docker daemon"; exit 1; }
        docker run --rm --network none --read-only --tmpfs /tmp:rw,mode=1777 \
            --user "$(id -u):$(id -g)" -e HOME=/work/home -e TMPDIR=/work/home \
            -v "$here/roundtrip:/rt:ro" -v "$work:/work" --entrypoint /bin/bash \
            "$IMG" -c 'Rscript /rt/roundtrip.R /work'
        ;;
    apptainer)
        src="$IMG"; [[ "$IMG" == *.sif ]] || src="docker-daemon:$IMG"
        export APPTAINER_CACHEDIR="${APPTAINER_CACHEDIR:-$base/apptainer-cache}"
        export APPTAINER_TMPDIR="${APPTAINER_TMPDIR:-$base/apptainer-tmp}"
        mkdir -p "$APPTAINER_CACHEDIR" "$APPTAINER_TMPDIR"
        apptainer exec --cleanenv --no-home --bind "$here/roundtrip:/rt:ro" --bind "$work:/work" \
            --pwd /work --env HOME=/work/home --env TMPDIR=/work/home \
            "$src" Rscript /rt/roundtrip.R /work
        ;;
    *) echo "unknown engine $ENGINE"; exit 2 ;;
esac
r_rc=$?

py compare.py; rc=$?
echo "table: $work/roundtrip_table.md"
if [[ $r_rc -eq 0 && $rc -eq 0 ]]; then echo "PASS h5ad_roundtrip ($ENGINE)"; exit 0; fi
echo "FAIL h5ad_roundtrip ($ENGINE): R side exit $r_rc, comparison exit $rc"
exit 1
