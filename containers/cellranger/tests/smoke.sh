#!/usr/bin/env bash
# Docker smoke test for this image. CI never builds this image (the release archive is not in
# the repository): the test is run locally after each build, together with smoke_apptainer.sh.
#
# Usage: tests/smoke.sh [IMAGE_REF]
#   IMAGE_REF defaults to ghcr.io/magic-analytics/<image directory name>:$(cat VERSION)
# Needs nothing but Docker and a checkout of magic-containers; works from any directory.
# Runs tests/checks.sh inside the image with: no network, a read-only root filesystem with a
# writable /tmp, the caller's uid:gid (no account in the image), the entrypoint bypassed, this
# tests/ directory and the lock file mounted read-only, and a fresh scratch working directory.
# MAGIC_SKIP_TESTRUN=1 in the caller's environment skips the bundled test run.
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
    -e MAGIC_SKIP_TESTRUN="${MAGIC_SKIP_TESTRUN:-0}" \
    -w /scratch \
    "$IMG" /magic-tests/checks.sh docker
rc=$?
if [[ $rc -eq 0 ]]; then echo "smoke (docker): all checks passed ($IMG)"; else echo "smoke (docker): FAILED ($IMG)"; fi
exit "$rc"
