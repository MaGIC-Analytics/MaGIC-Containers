#!/usr/bin/env bash
# Docker smoke test for this image (the only test script the CI workflow runs).
#
# Usage: tests/smoke.sh [IMAGE_REF]
#   IMAGE_REF defaults to ghcr.io/magic-analytics/<image directory name>:$(cat VERSION)
# Needs nothing but Docker and a checkout of magic-containers; works from any directory.
# Runs tests/checks.sh inside the image with: no network, a read-only root filesystem with a
# writable /tmp, the caller's uid:gid (no account in the image), the entrypoint bypassed, this
# tests/ directory and the lock file mounted read-only, and a fresh scratch working directory.
# Then, when a Python image is in the local Docker daemon (MAGIC_ROUNDTRIP_PYTHON_IMAGE, default
# ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0), the .h5ad round trip of tests/h5ad_roundtrip.sh.
# Exit status 0 only when every check passed.

set -uo pipefail

here="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd -P)"
imgdir="$(dirname -- "$here")"
name="$(basename -- "$imgdir")"
version="$(tr -d '[:space:]' <"$imgdir/VERSION")"
IMG="${1:-ghcr.io/magic-analytics/${name}:${version}}"

if ! docker image inspect "$IMG" >/dev/null 2>&1; then
    echo "FAIL image_present: $IMG not found in the local Docker daemon" >&2
    exit 1
fi
echo "smoke (docker): $IMG"

# Scratch space lives on tmpfs mounts inside the container, so nothing is written on the host.
docker run --rm \
    --network none \
    --read-only \
    --tmpfs /tmp:rw,exec,mode=1777 \
    --tmpfs /scratch:rw,exec,mode=1777 \
    --user "$(id -u):$(id -g)" \
    --entrypoint /bin/bash \
    -v "$here:/magic-tests:ro" \
    -v "$imgdir/environment.lock.txt:/magic-lock/environment.lock.txt:ro" \
    -w /scratch \
    "$IMG" /magic-tests/checks.sh docker
rc=$?

# The .h5ad round trip with Python anndata (tests/h5ad_roundtrip.sh) needs a Python image in the
# local Docker daemon; without one it is skipped (CI has none).
PY_IMG="${MAGIC_ROUNDTRIP_PYTHON_IMAGE:-ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0}"
if docker image inspect "$PY_IMG" >/dev/null 2>&1; then
    rt="$(bash "$here/h5ad_roundtrip.sh" "$PY_IMG" "$IMG" docker 2>&1)"; rrc=$?
    printf '%s\n' "$rt" | grep -E '^(PASS|FAIL) h5ad_roundtrip|^table: '
    [[ $rrc -eq 0 ]] || rc=1
else
    echo "SKIP h5ad_roundtrip: $PY_IMG not in the local Docker daemon"
fi
if [[ $rc -eq 0 ]]; then echo "smoke (docker): all checks passed ($IMG)"; else echo "smoke (docker): FAILED ($IMG)"; fi
exit "$rc"
