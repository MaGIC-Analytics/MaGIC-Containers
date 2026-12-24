#!/usr/bin/env bash
# Apptainer smoke test for this image, run on the host (not in CI, not through nfx).
#
# Usage: [MAGIC_SMOKE_GPU=0] tests/smoke_apptainer.sh [IMAGE_REF]
#   IMAGE_REF defaults to ghcr.io/magic-analytics/<image directory name>:$(cat VERSION) and must
#   be in the local Docker daemon (it is read with the docker-daemon: transport).
#   The GPU is passed in with --nv when `nvidia-smi -L` succeeds on the host, and check gpu then
#   requires a visible device. MAGIC_SMOKE_GPU=0 runs without --nv (GPU hidden).
# Runs tests/checks.sh in ONE `apptainer exec --cleanenv --no-home docker-daemon:<image>:<tag>`
# (each exec converts the whole image), as the calling user, on the read-only image, without
# network (--net --network none: loopback only), with this tests/ directory, both lock files and
# a fresh scratch directory bound explicitly and --pwd set. The container's /tmp is a folder of
# that scratch directory, so nothing the image writes to /tmp reaches the host's /tmp.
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

gpu_args=()
if [[ "${MAGIC_SMOKE_GPU:-auto}" != 0 ]] && nvidia-smi -L >/dev/null 2>&1; then
    gpu_args=(--nv --env MAGIC_EXPECT_GPU=1)
fi

mkdir -p "$base"
export APPTAINER_CACHEDIR="${APPTAINER_CACHEDIR:-$base/cache}"
export APPTAINER_TMPDIR="${APPTAINER_TMPDIR:-$base/tmp}"
mkdir -p "$APPTAINER_CACHEDIR" "$APPTAINER_TMPDIR"
scratch="$(mktemp -d "$base/${name}.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/tmp" "$scratch/ctmp"
echo "smoke (apptainer $(apptainer --version 2>/dev/null | awk '{print $NF}')${gpu_args:+, --nv}): $IMG"

apptainer exec --cleanenv --no-home \
    --net --network none \
    "${gpu_args[@]}" \
    --bind "$here:/magic-tests:ro" \
    --bind "$imgdir/environment.lock.txt:/magic-lock/environment.lock.txt:ro" \
    --bind "$imgdir/requirements.pip.lock.txt:/magic-lock/requirements.pip.lock.txt:ro" \
    --bind "$scratch:/scratch" \
    --bind "$scratch/ctmp:/tmp" \
    --pwd /scratch \
    --env TMPDIR=/scratch/tmp \
    "docker-daemon:$IMG" \
    /bin/bash /magic-tests/checks.sh apptainer
rc=$?
if [[ $rc -eq 0 ]]; then echo "smoke (apptainer): all checks passed ($IMG)"; else echo "smoke (apptainer): FAILED ($IMG)"; fi
exit "$rc"
