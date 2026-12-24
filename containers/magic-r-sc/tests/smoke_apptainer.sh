#!/usr/bin/env bash
# Apptainer smoke test for this image, run on the host (not in CI, not through nfx).
#
# Usage: tests/smoke_apptainer.sh [IMAGE_REF]
#   IMAGE_REF defaults to ghcr.io/magic-analytics/<image directory name>:$(cat VERSION) and must
#   be in the local Docker daemon (it is read with the docker-daemon: transport).
# Runs tests/checks.sh in ONE `apptainer exec --cleanenv --no-home docker-daemon:<image>:<tag>`
# (each exec converts the whole image), as the calling user, on the read-only image, with this
# tests/ directory, the lock file and a fresh scratch directory bound explicitly and --pwd set.
# Then, when a Python image is in the local Docker daemon (MAGIC_ROUNDTRIP_PYTHON_IMAGE, default
# ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0), the .h5ad round trip of tests/h5ad_roundtrip.sh
# with its R side under Apptainer.
#
# Scratch, Apptainer cache and Apptainer temporary files go under
#   ${MAGIC_SMOKE_SCRATCH:-<workspace>/.nfx-home/smoke_apptainer}
# (<workspace> is the directory that holds magic-containers), never under /tmp, unless
# APPTAINER_CACHEDIR / APPTAINER_TMPDIR are already set by the caller.
# Exit status 0 only when every check passed.

set -uo pipefail

here="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd -P)"
imgdir="$(dirname -- "$here")"
name="$(basename -- "$imgdir")"
version="$(tr -d '[:space:]' <"$imgdir/VERSION")"
IMG="${1:-ghcr.io/magic-analytics/${name}:${version}}"
ws="$(cd -- "$imgdir/../../.." && pwd -P)"
base="${MAGIC_SMOKE_SCRATCH:-$ws/.nfx-home/smoke_apptainer}"

command -v apptainer >/dev/null || { echo "FAIL apptainer_present: apptainer not on PATH" >&2; exit 1; }
if ! docker image inspect "$IMG" >/dev/null 2>&1; then
    echo "FAIL image_present: $IMG not found in the local Docker daemon" >&2
    exit 1
fi

mkdir -p "$base"
export APPTAINER_CACHEDIR="${APPTAINER_CACHEDIR:-$base/cache}"
export APPTAINER_TMPDIR="${APPTAINER_TMPDIR:-$base/tmp}"
mkdir -p "$APPTAINER_CACHEDIR" "$APPTAINER_TMPDIR"
scratch="$(mktemp -d "$base/${name}.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/tmp"
echo "smoke (apptainer $(apptainer --version 2>/dev/null | awk '{print $NF}')): $IMG"

apptainer exec --cleanenv --no-home \
    --bind "$here:/magic-tests:ro" \
    --bind "$imgdir/environment.lock.txt:/magic-lock/environment.lock.txt:ro" \
    --bind "$scratch:/scratch" \
    --pwd /scratch \
    --env TMPDIR=/scratch/tmp \
    "docker-daemon:$IMG" \
    /bin/bash /magic-tests/checks.sh apptainer
rc=$?

# The .h5ad round trip with Python anndata (tests/h5ad_roundtrip.sh) needs a Python image in the
# local Docker daemon; without one it is skipped (CI has none).
PY_IMG="${MAGIC_ROUNDTRIP_PYTHON_IMAGE:-ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0}"
if docker image inspect "$PY_IMG" >/dev/null 2>&1; then
    rt="$(bash "$here/h5ad_roundtrip.sh" "$PY_IMG" "$IMG" apptainer 2>&1)"; rrc=$?
    printf '%s\n' "$rt" | grep -E '^(PASS|FAIL) h5ad_roundtrip|^table: '
    [[ $rrc -eq 0 ]] || rc=1
else
    echo "SKIP h5ad_roundtrip: $PY_IMG not in the local Docker daemon"
fi
if [[ $rc -eq 0 ]]; then echo "smoke (apptainer): all checks passed ($IMG)"; else echo "smoke (apptainer): FAILED ($IMG)"; fi
exit "$rc"
